import 'dart:async';
import 'dart:math' as math;

import '../../../../../core/base/base_view_model.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/network/api_result.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../data/models/buan_tasks/steps.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../../view_model/soon_when_unavailable.dart';
import '../../buan_task_events.dart';
import '../../widgets/task_dates.dart';
import 'step_source.dart';

enum StepSensorState { starting, active, denied, unavailable }

/// E9 · Adım At. Cihaz adımını sunucuya `{date, steps}` olarak bildirir;
/// günlük üst limiti ve ödülü sunucu uygular. Canlıda mobil BU'AN kapalıyken (`buan/mobil-durumu` `etkin:false` →
/// [UnavailableException]) [soon]: sayfa açık durmaz (Kazan'a döner), sensör (Sağlık izni) hiç açılmaz.
class StepsViewModel extends LoadableViewModel<StepsSummary> with SoonWhenUnavailable<StepsSummary> {
  StepsViewModel(
    this._repo, {
    required StepSensor sensor,
    required StepTracker tracker,
    DateTime Function()? clock,
    Future<bool?> Function()? mobileLoginOpen,
    this.sensorTimeout = const Duration(seconds: 6),
  }) : _sensor = sensor,
       _tracker = tracker,
       _clock = clock ?? DateTime.now,
       _mobileLoginProbe = mobileLoginOpen;

  final StepsRepository _repo;
  final StepSensor _sensor;
  final StepTracker _tracker;
  final DateTime Function() _clock;
  final Future<bool?> Function()? _mobileLoginProbe;
  final Duration sensorTimeout;

  /// Sunucu adımı yalnız uygulamadan (mobil kanal) açılan oturumla kabul eder; bu oturum sitenin kanalından.
  static const mobileChannelRequired = 'buan.mobil_kanal_gerekli';

  bool _channelBlocked = false;
  bool? _mobileLoginOpen;

  StreamSubscription<int>? _sub;
  Timer? _timeout;
  StepSensorState _sensorState = StepSensorState.starting;
  bool _needsDisclosure = false;
  int _device = 0;
  bool _syncing = false;
  DateTime? _syncedAt;
  int _pendingAward = 0;

  /// Sunucuya son bildirilen bugünkü toplam (günlük toplam veren kaynakta değişmediyse yeniden gönderilmez).
  int _reported = 0;

  /// Özet, `_reported` ve `_device` hangi güne ait (gece yarısı geçince sıfırlanır).
  String? _day;
  bool get _dailyTotal => _sensor is DailyTotalSensor;
  AppException? _error;

  /// Sağlık kaynağından okunan önceki 6 gün (sunucu özeti geçmiş vermezse grafik bundan çizilir) ve okunduğu gün.
  List<StepDay> _deviceWeek = const [];
  String? _deviceWeekDay;

  /// Cihazdan son okuma anı ("Health Connect · 2 dk önce güncellendi").
  DateTime? _readAt;

  StepSensorState get sensorState => _sensorState;

  /// İzinlerden önceki bilgilendirme henüz onaylanmadı: ekranda o gösterilir, sensör (izin soruları) açılmaz, adım
  /// bildirilmez. "Devam et" → [acceptDisclosure].
  bool get needsDisclosure => _needsDisclosure;
  bool get syncing => _syncing;
  DateTime? get syncedAt => _syncedAt;
  DateTime? get readAt => _readAt;
  AppException? get error => _error;

  /// Sunucu adımı bu oturumla kabul etmiyor ([mobileChannelRequired]): puan yazılmaz, adım sayılmaya devam eder.
  bool get channelBlocked => _channelBlocked;

  /// [channelBlocked] iken yeniden giriş puanı açar mı (uygulamadan giriş sunucuda açık). Kapalı ya da bilinmiyorsa
  /// "Giriş yap" önerilmez.
  bool get reloginHelps => _mobileLoginOpen ?? false;

  /// Günlük toplamı Apple Sağlık / Health Connect'ten mi okunuyor (yoksa cihazın kendi adım sayarı: sağlık kaynağına
  /// adım gelmeyen telefonlarda [HealthStepSensor] de onu okur).
  bool get healthSource => _dailyTotal && !(_sensor is HealthStepSensor && _sensor.phoneSource);

  /// Haftalık grafiğin önceki günleri: sunucunun verdiği, yoksa sağlık kaynağından okunan.
  List<StepDay> get week => weekFromServer ? summary!.week : _deviceWeek;

  /// Önceki günler sunucudan mı (o zaman haftalık hedef gün sayısı da sunucunun: [StepsSummary.weeklyTargetDays]).
  /// Sağlık kaynağından okunan haftada sunucunun hedefi yoktur; uydurulmaz.
  bool get weekFromServer => summary?.week.isNotEmpty ?? false;

  /// Yeniden yüklenirken (gece yarısı, Tekrar dene) eski özet: halka boşalmaz, düğme "0 adım kaldı" demez.
  StepsSummary? get summary => state.dataOrPrevious;

  int get todaySteps => math.max(summary?.steps ?? 0, _device);
  int get goal => summary?.goal ?? 0;
  bool get reached => goal > 0 && todaySteps >= goal;
  bool get claimed => summary?.claimed ?? false;
  bool get pendingApproval => claimed && (summary?.pendingApproval ?? false);
  int get remaining => math.max(0, goal - todaySteps);
  double get progress => goal <= 0 ? 0 : math.min(1, todaySteps / goal);

  // TODO(varsayım): Mesafe ve aktif süre cihazda tahmin edilir (adım 0,75 m; dakikada ~110 adım).
  double get distanceKm => todaySteps * 0.00075;
  int get activeMinutes => (todaySteps / 110).round();

  /// Hedefe ulaşılan gün sayısı (önceki günler + bugün).
  int get goalDays => week.where((d) => d.steps >= goal).length + (reached ? 1 : 0);

  @override
  Future<ApiResult<StepsSummary>> fetch() => _repo.summary();

  /// Ekran açılınca: sunucu özeti + sensör dinleme. Özet kapalı dönerse ([soon]) sensör açılmaz: kazanılamayacak
  /// görev için Sağlık / hareket izni istenmez. Bilgilendirme onaylanmadıysa ([needsDisclosure]) yalnız özet yüklenir.
  Future<void> start() async {
    _needsDisclosure = !_tracker.disclosed;
    final now = _clock();
    _day = isoDay(now);
    // Günlük toplam veren kaynakta bugün en son okunan toplam: okuma bitmeden düşük sayı (sunucunun eski değeri)
    // görünmez.
    _device = math.max(_tracker.today(now), _dailyTotal ? _tracker.knownToday(now) : 0);
    await load();
    if (isDisposed || soon || _needsDisclosure) return;
    await _begin();
  }

  /// Bilgilendirmede "Devam et": onay saklanır, izinler ancak şimdi sorulur.
  Future<void> acceptDisclosure() async {
    if (!_needsDisclosure) return;
    _needsDisclosure = false;
    notify();
    await _tracker.markDisclosed();
    if (isDisposed || soon) return;
    await _begin();
  }

  Future<void> _begin() async {
    _listen();
    if (_device > (summary?.steps ?? 0)) await _autoSync();
    await _sendYesterday();
  }

  /// Gün değiştiyse dünün değerlerini bırakır (özet [_rollDay]/[_newDay] ile yeniden yüklenir).
  bool _resetIfNewDay(DateTime now) {
    final day = isoDay(now);
    if (_day == null || _day == day) return false;
    _day = day;
    _reported = 0;
    _device = _dailyTotal ? 0 : _tracker.today(now);
    return true;
  }

  /// Bildirim/ödül öncesi: gün değiştiyse bugünün özetini yükler.
  Future<void> _rollDay() async {
    if (_resetIfNewDay(_clock())) await load();
  }

  /// Ekran açıkken gece yarısı geçti: bugünün özeti, gerekirse eşitleme ve dünün son toplamı.
  Future<void> _newDay() async {
    await load();
    if (isDisposed) return;
    if (_device > (summary?.steps ?? 0)) await _autoSync();
    if (isDisposed) return;
    await _sendYesterday();
  }

  /// Gece yarısından sonraki ilk açılışta dünün son toplamı bir kez daha (sunucu düşük değeri yok sayar).
  Future<void> _sendYesterday() async {
    final sensor = _sensor;
    final now = _clock();
    if (sensor is! DailyTotalSensor || state is! ViewSuccess || _channelBlocked || _tracker.yesterdaySent(now)) return;
    final total = await sensor.yesterdayTotal();
    if (isDisposed || total == null || total <= 0 || total > maxDailySteps) return;
    final r = await _repo.report(date: isoDay(now.subtract(const Duration(days: 1))), steps: total);
    if (isDisposed) return;
    if (r case Success(:final data)) {
      _pendingAward += data.awarded;
      await _tracker.markYesterdaySent(now);
      if (data.awarded > 0) BuanTaskEvents.changed();
      notify();
    }
  }

  void _listen() {
    _sub?.cancel();
    _sensorState = StepSensorState.starting;
    _timeout = Timer(sensorTimeout, () {
      if (_sensorState == StepSensorState.starting) {
        _sensorState = StepSensorState.unavailable;
        notify();
      }
    });
    _sub = _sensor.stepsSinceBoot().listen(
      (raw) {
        // Son savunma: günlük toplam tavanı aşamaz (kaynaklar zaten ayıklar; sunucu da reddeder, gösterilmez).
        if (_dailyTotal && (raw < 0 || raw > maxDailySteps)) return;
        final now = _clock();
        final newDay = _resetIfNewDay(now);
        _device = _dailyTotal ? raw : _tracker.record(raw, now);
        _sensorState = StepSensorState.active;
        _readAt = now;
        notify();
        // İzin verildi, kaynak okunuyor: geçmiş günler de okunabilir (günde bir kez).
        unawaited(_loadDeviceWeek());
        if (newDay) {
          unawaited(_newDay());
          return;
        }
        // Günlük toplam veren kaynakta yükselen değer kendiliğinden bildirilir (görev eşiği sunucuda).
        if (_dailyTotal && state is ViewSuccess && _device > math.max(_reported, summary?.steps ?? 0)) _autoSync();
      },
      onError: (Object e) {
        _sensorState = e is StepSensorException && e.denied ? StepSensorState.denied : StepSensorState.unavailable;
        notify();
      },
    );
  }

  /// Sunucu geçmiş vermiyorsa önceki 6 günü sağlık kaynağından okur; gün başına bir kez.
  Future<void> _loadDeviceWeek() async {
    final sensor = _sensor;
    final day = _day;
    if (sensor is! DailyTotalSensor || day == null || _deviceWeekDay == day) return;
    if (summary?.week.isNotEmpty ?? false) return;
    _deviceWeekDay = day;
    final days = await sensor.previousDays(6);
    if (isDisposed || _day != day) return;
    _deviceWeek = days;
    notify();
  }

  /// "Adımlarımı güncelle": sağlık kaynağından bugünün toplamını hemen okur (akış dakikada bir okur), sonra
  /// sunucuya bildirir. Cihaz sayarında son okunan değer bildirilir.
  Future<void> updateSteps() async {
    if (_syncing) return;
    final sensor = _sensor;
    if (sensor is DailyTotalSensor && _sensorState == StepSensorState.active) {
      await _rollDay();
      if (isDisposed) return;
      final total = await sensor.todayTotal();
      if (isDisposed) return;
      if (total != null && total >= 0 && total <= maxDailySteps) {
        _device = math.max(_device, total);
        _readAt = _clock();
      }
    }
    await sync();
  }

  /// Ayarlardan dönünce yeniden dene.
  void retrySensor() {
    _timeout?.cancel();
    _listen();
    notify();
  }

  /// Bugünkü adımı bildirir. Sunucu hedef tamamsa ödülü verir (yanıt `awarded`).
  Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    notify();
    await _rollDay();
    if (isDisposed) return;
    final now = _clock();
    final r = await _repo.report(date: isoDay(now), steps: todaySteps);
    if (isDisposed) return;
    _syncing = false;
    switch (r) {
      case Success(:final data):
        _channelBlocked = false;
        _syncedAt = now;
        _reported = math.max(_reported, data.steps);
        _pendingAward += data.awarded;
        final prev = summary;
        // Hedef 0: bildirim işlendi ama özet okunamadı (canlıda bildirim sonrası görev listesi hatası). Hedef, ödül ve
        // alındı durumu eski özetten kalır; yalnız sunucunun kabul ettiği adım ve verilen ödül alınır.
        final known = data.goal > 0;
        if (data.awarded > 0 || (known && (data.claimed != prev?.claimed || data.pendingApproval != prev?.pendingApproval))) {
          BuanTaskEvents.changed();
        }
        if (known) {
          state = ViewSuccess(data);
        } else if (prev != null) {
          state = ViewSuccess(prev.copyWith(steps: data.steps, awarded: data.awarded));
        } else {
          notify();
        }
      // Oturum sitenin kanalından: ekranda kalıcı not, snackbar yok; kendiliğinden gönderim bu ekranda durur. Yeniden
      // giriş ancak uygulamadan giriş sunucuda açıksa önerilir (kapalıyken giriş yine sitenin kanalına düşer: döngü).
      case Failure(error: ForbiddenException(code: mobileChannelRequired)):
        _channelBlocked = true;
        notify();
        await _probeMobileLogin();
      case Failure(:final error):
        _error = error;
        notify();
    }
  }

  /// Kendiliğinden gönderim (açılış, sensör, gece yarısı); kanal reddinden sonra yalnız kişi düğmeye basınca denenir.
  Future<void> _autoSync() async {
    if (!_channelBlocked) await sync();
  }

  /// Uygulamadan giriş açık mı (ekran başına bir kez; öğrenilemediyse sonraki retten sonra yeniden sorulur).
  Future<void> _probeMobileLogin() async {
    final probe = _mobileLoginProbe;
    if (probe == null || _mobileLoginOpen != null) return;
    final open = await probe();
    if (isDisposed) return;
    _mobileLoginOpen = open;
    notify();
  }

  /// "750 BUAN'ı al".
  Future<void> claim() async {
    await _rollDay();
    if (isDisposed || !reached || claimed) return;
    await sync();
  }

  /// Gösterilmemiş ödül tutarını bir kez döndürür (toast + konfeti için).
  int takeAward() {
    final a = _pendingAward;
    _pendingAward = 0;
    return a;
  }

  void clearError() => _error = null;

  @override
  void dispose() {
    _sub?.cancel();
    _timeout?.cancel();
    super.dispose();
  }
}
