import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:health/health.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../../core/storage/cache_store.dart';
import '../../../../../data/models/buan_tasks/steps.dart';
import '../../widgets/task_dates.dart';

/// Günlük adım tavanı: sunucu üstünü kabul etmez (`buan.adim_tavan_asildi`). Bir günde bundan fazlası sayarın hatalı
/// okumasıdır (Xiaomi Redmi Note 11'de 500 bin göründü; bkz. [StepTracker.record]); hiçbir kaynaktan kabul edilmez.
/// Gösterilseydi her bildirim reddedilir, o gün puan da yazılmazdı. Gösterme ve gönderme yolları da ayrıca denetler.
const maxDailySteps = 100000;

/// Eksi, [maxDailySteps] üstü ya da [span] süresinde atılamayacak kadar büyük ([maxStepsIn]; ör. gece 00:30'da 15 bin)
/// okuma yok sayılır (null).
int? _sane(int? steps, [Duration? span]) =>
    steps == null || steps < 0 || steps > maxDailySteps || (span != null && steps > maxStepsIn(span)) ? null : steps;

/// Bir saatte en çok bu kadar adım (saniyede ~5,5; koşuda saatte ~11.000). Daha hızlı artış sayım değil, sayarın ya da
/// bir uygulamanın hatalı kaydıdır. Telefonun adım geçmişi (`StepHistory.kt`) de aynı sınırı kullanır.
const maxStepsPerHour = 20000;

/// Okuma anlarındaki kayma için pay: sayar birkaç saniyelik adımı geç bildirebilir.
const stepSlack = 200;

/// [span] sürede atılabilecek en çok adım: süreyle orantılı ([maxStepsPerHour]) + [stepSlack]. Ani sıçrama (birkaç
/// saniyede binlerce adım, birden 20 bin) hiçbir kaynaktan kabul edilmez; saat geri alındıysa yalnız pay.
int maxStepsIn(Duration span) =>
    stepSlack + (math.max(0, span.inMilliseconds) * maxStepsPerHour / Duration.millisecondsPerHour).floor();

/// Adım sensörü hatası: izin reddi veya donanım/platform desteği yok.
class StepSensorException implements Exception {
  const StepSensorException({required this.denied});
  final bool denied;
}

/// Cihaz adım sayacı soyutlaması (test edilebilirlik + web yedeği).
abstract interface class StepSensor {
  /// Son açılıştan bu yana toplam adım. Hata → [StepSensorException].
  Stream<int> stepsSinceBoot();
}

/// Günün toplam adımını veren kaynak (Apple Sağlık / Health Connect): değer doğrudan bugünün toplamıdır,
/// [StepTracker] ile çevrilmez.
abstract interface class DailyTotalSensor implements StepSensor {
  /// Dünün son toplamı (gece yarısından sonra bir kez daha bildirilir); okunamazsa null.
  Future<int?> yesterdayTotal();

  /// Bugünün toplamı hemen ("Adımlarımı güncelle"; akış dakikada bir okur); okunamazsa null.
  Future<int?> todayTotal();

  /// Bugünden önceki [count] günün toplamları, eskiden yeniye (haftalık grafik; sunucu geçmiş vermez). Ya [count]
  /// günün hepsi (kaydı olmayan gün 0) ya da hiçbiri: bir gün bile okunamazsa ya da izin yoksa boş.
  Future<List<StepDay>> previousDays(int count);
}

/// Canlı BU'AN adım görevi: HealthKit (iOS) / Health Connect (Android) günlük toplamı, açılışta, dakikada bir ve uygulama
/// öne gelince. Bugün en son okunan toplam telefonda saklanır ([StepTracker.knownToday]): ekran açılınca okuma bitmeden
/// o gösterilir, gün içinde gösterilen sayı düşmez (sağlık kaynakları adımları gecikmeli, toplu yazar).
/// Yalnız `STEPS` okuma izni istenir. Her kaynakta elle girilen adımlar sayılmaz.
///
/// Sağlık kaynağına adım gelmeyebilir: Health Connect Android 9–13'te ayrı uygulamadır (çoğu telefonda kurulu değil),
/// kendi telefon sayacı Android 14 ve SDK eklentisi 20 ister, Google servisi olmayan Huawei'de hiç yoktur; iOS'ta Apple
/// Sağlık okuma izni reddedilirse iOS bunu söylemez, toplam hep 0 gelir. Bu yüzden telefonun kendi kaydı da okunur ve
/// büyüğü bildirilir (toplanmaz: sağlık kaynağı aynı adımları zaten içerebilir):
/// - [history] telefonun adım geçmişi: iOS'ta CoreMotion, Android'de Play hizmetlerinin Recording API'si. Uygulama
///   kapalıyken de kaydeder, günün tamamı ve önceki günler bilinir. İzin adım ekranında sorulur; Android'de kayıt
///   izinden sonra başlar.
/// - [tracker] (yalnız Android) telefonun adım sayarı (TYPE_STEP_COUNTER): Play hizmetleri olmayan telefonlarda da
///   çalışır ama önceki okumadan beri toplamı bilir, hangi saatte atıldığını bilmez: [history] yoksa gece yarısını aşan
///   artış süreye göre iki güne bölünür ([StepTracker.record]); canlı artış da ondan.
/// Hiçbiri yoksa sensör "kullanılamıyor" (izin reddedildiyse "izin yok") olur.
class HealthStepSensor implements DailyTotalSensor {
  HealthStepSensor({
    Health? health,
    this.interval = const Duration(minutes: 1),
    StepTracker? tracker,
    Stream<int> Function()? phoneSteps,
    Future<bool> Function({required bool ask})? phonePermission,
    PhoneStepHistory? history,
    this.phoneEvery = const Duration(minutes: 1),
    DateTime Function()? clock,
  }) : _health = health ?? Health(),
       _tracker = tracker,
       _phoneSteps = phoneSteps ?? (() => _pedometer),
       _phonePermission = phonePermission ?? activityPermission,
       _history = history ?? const PhoneStepHistory(),
       _clock = clock ?? DateTime.now;

  final Health _health;
  final Duration interval;
  final StepTracker? _tracker;
  final Stream<int> Function() _phoneSteps;
  final Future<bool> Function({required bool ask}) _phonePermission;
  final PhoneStepHistory _history;
  final DateTime Function() _clock;

  /// Telefon sayarındaki artış en sık bu aralıkla bildirilir (her adımda sunucuya gidilmez; sunucu dakikada 6 istek
  /// kabul eder). İlk okuma hemen bildirilir.
  final Duration phoneEvery;

  static const _types = [HealthDataType.STEPS];

  /// Uygulamada tek akış: eklentinin olay kanalına ikinci kez abone olunursa ilk dinleyici susar (adım ekranı açıkken
  /// açılış okuması yaparsa). Yayın akışı dinleyicileri paylaştırır; sonra katılan bir sonraki adımı bekler.
  static final Stream<int> _pedometer = Pedometer.stepCountStream.map((e) => e.steps);

  /// Son bildirilen bugünkü değer telefonun kendi kaydından mı geldi (sağlık kaynağı yok ya da daha az sayıyor).
  /// Ekrandaki kaynak satırı buna göre "Adım sayar" der.
  bool get phoneSource => _phoneSource;
  bool _phoneSource = false;

  bool get _android => defaultTargetPlatform == TargetPlatform.android;
  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;
  bool get _usesPhone => _tracker != null && _android;

  /// Android "Fiziksel etkinlik" izni. Önce durum okunur: Android 8–9'da bu izin yoktur, `status` verildi der ama
  /// eklentinin `request()`'i reddedildi döndürür (adım sayar boşuna kapanırdı).
  static Future<bool> activityPermission({required bool ask}) async {
    try {
      var status = await Permission.activityRecognition.status;
      if (!status.isGranted && ask) status = await Permission.activityRecognition.request();
      return status.isGranted;
    } on Object {
      return false;
    }
  }

  /// Sağlık kaynağının aralık toplamı; okunamazsa hata, kayıt yoksa 0 (ya da null).
  ///
  /// Android'de paket, elle girilenleri ayıklarken tüm uygulamaların kayıtlarını toplar: Samsung Health, Google Fit, saat
  /// uygulaması ve Health Connect'in telefon sayacı aynı yürüyüşü ayrı ayrı yazar, toplam iki üç katına çıkardı. Bu yüzden
  /// kayıtlar uygulamaya göre toplanır ve en büyüğü alınır (Health Connect'in kendi birleştirmesi de aynı adımı iki kez
  /// saymaz). iOS'ta Apple Sağlık toplamı kaynakları zaten tekilleştirir.
  ///
  /// Hatalı kayıtlar: süresine göre olamayacak kadar çok adımlı kayıt ([maxStepsIn]; ör. aylık toplamı tek kayda
  /// yazan uygulama) ya da eksi kayıt sayılmaz; günlük tavanı aşan uygulama hiç sayılmaz. Diğerleri kalır.
  Future<int?> _healthTotal(DateTime from, DateTime to) async {
    if (!_android) return _health.getTotalStepsInInterval(from, to, includeManualEntry: false);
    final points = await _health.getHealthDataFromTypes(
      types: _types,
      startTime: from,
      endTime: to,
      recordingMethodsToFilter: const [RecordingMethod.manual],
    );
    final bySource = <String, num>{};
    for (final p in points) {
      if (p.value case NumericHealthValue(:final numericValue)
          when numericValue >= 0 && numericValue <= maxStepsIn(p.dateTo.difference(p.dateFrom))) {
        bySource.update(p.sourceName, (v) => v + numericValue, ifAbsent: () => numericValue);
      }
    }
    return bySource.values.where((v) => v <= maxDailySteps).fold<num>(0, math.max).round();
  }

  /// Aralığın (bir gün) sağlık toplamı ve telefonun adım geçmişi (izin varsa); günlük tavanı ya da aralığın süresine göre
  /// olabilecek en çok adımı aşan değer okunmamış sayılır. İkisi de yoksa ve sağlık okuması hata verdiyse hata.
  Future<({int? health, int? phone})> _read(DateTime from, DateTime to, {bool health = true}) async {
    final span = to.difference(from);
    int? h;
    Object? error;
    if (health) {
      try {
        h = _sane(await _healthTotal(from, to), span);
      } on Object catch (e) {
        error = e;
      }
    }
    final phone = await _history.status() == PhoneStepHistory.authorized
        ? _sane(await _history.steps(from, to), span)
        : null;
    if (h == null && phone == null && error != null) throw error;
    return (health: h, phone: phone);
  }

  /// Aralığın toplamı: sağlık kaynağı ile telefonun adım geçmişinden büyüğü; ikisi de yoksa null.
  Future<int?> _total(DateTime from, DateTime to) async {
    final r = await _read(from, to);
    return r.health == null && r.phone == null ? null : math.max(r.health ?? 0, r.phone ?? 0);
  }

  /// Bugünün değeri: sağlık toplamı, telefonun adım geçmişi ve telefon sayarının bugünkü değerinden büyüğü; hiçbiri
  /// yoksa null. Kaynak satırı için [phoneSource] da burada belirlenir.
  int? _merge(int? health, int? history, DateTime now) {
    final phone = math.max(history ?? 0, _usesPhone ? _tracker!.today(now) : 0);
    // Hiç okuma yoksa kaynak satırı değişmez (izin anındaki kaynak kalır).
    if (health == null && history == null && phone == 0) return null;
    _phoneSource = health == null || phone > health;
    return math.max(health ?? 0, phone);
  }

  @override
  Stream<int> stepsSinceBoot() {
    if (kIsWeb) return Stream.error(const StepSensorException(denied: false));
    return Stream.fromFuture(_authorize()).asyncExpand(
      (a) => a.health || a.history || a.phone
          ? _watch(health: a.health, history: a.history, phone: a.phone, phoneDenied: a.phoneDenied)
          : Stream<int>.error(StepSensorException(denied: a.denied)),
    );
  }

  /// İzinler: Android'de önce "Fiziksel etkinlik" (telefon sayarı ve adım geçmişi), sonra Health Connect okuma izni;
  /// iOS'ta Apple Sağlık, sonra (henüz sorulmadıysa) Hareket ve Fitness.
  Future<({bool health, bool history, bool phone, bool phoneDenied, bool denied})> _authorize() async {
    var available = false;
    try {
      await _health.configure();
      available = await _health.isHealthConnectAvailable();
    } on Object {
      available = false;
    }
    final phone = _usesPhone && await _phonePermission(ask: true);
    if (phone) {
      // Kişi adım görevini açtı ve izin verdi: açılıştaki sessiz okumalar da telefonu okuyabilir.
      await _tracker!.markConsent();
      // Adım geçmişinin kaydı izinden sonra başlar (tekrar istemek zararsız; uygulama kapalıyken de kaydeder).
      await _history.subscribe();
    }
    var health = false;
    if (available) {
      try {
        health = await _health.requestAuthorization(_types, permissions: const [HealthDataAccess.READ]);
      } on Object {
        health = false;
      }
    }
    // iPhone'un kendi kaydı: ilk sorgu izni sorar.
    if (_ios && await _history.status() == PhoneStepHistory.notDetermined) {
      final now = _clock();
      // Kişinin cevabı beklenir.
      await _history.steps(DateTime(now.year, now.month, now.day), now, timeout: const Duration(minutes: 2));
    }
    final historyStatus = await _history.status();
    final history = historyStatus == PhoneStepHistory.authorized;
    _phoneSource = !health;
    // Telefonun kendi sayımına izin verilmedi: Android'de "Fiziksel etkinlik", iOS'ta Hareket ve Fitness (Apple Sağlık
    // reddi bilinmez; ikisi de kapalıysa toplam hep 0 kalırdı).
    final phoneDenied =
        (_usesPhone && !phone) ||
        (_ios && (historyStatus == PhoneStepHistory.denied || historyStatus == PhoneStepHistory.restricted));
    return (
      health: health,
      history: history,
      phone: phone,
      phoneDenied: phoneDenied,
      denied: (available && !health) || phoneDenied,
    );
  }

  /// Sağlık toplamı ve adım geçmişi [interval] aralıkla ve uygulama öne gelince hemen (her okuma bildirilir: "…
  /// güncellendi"; uygulama arka plandayken okunmaz), telefon sayarı geldikçe (değer değiştiyse, en sık [phoneEvery]
  /// aralıkla). Bildirilen değer bugünün toplamıdır; bugün daha önce bilinenin altına düşmez.
  Stream<int> _watch({required bool health, required bool history, required bool phone, required bool phoneDenied}) {
    late final StreamController<int> out;
    Timer? poll, pending, first;
    AppLifecycleListener? lifecycle;
    StreamSubscription<int>? phoneSub;
    int? hc, hist;
    String? readDay, lastDay;
    // Son sağlık / geçmiş okumasındaki telefon sayarı: okumadan sonraki artış canlı eklenir (geçmiş dakikada bir
    // okunur; arada yürüyen kişinin sayısı dursun istenmez).
    var phoneAtRead = 0;
    int? last;
    var lastAt = DateTime.fromMillisecondsSinceEpoch(0);
    var phoneSeen = false;
    var listening = true;

    void emit({bool always = true}) {
      pending?.cancel();
      pending = null;
      final now = _clock();
      final day = isoDay(now);
      final today = readDay == day;
      var value = _merge(today ? hc : null, today ? hist : null, now) ?? 0;
      if (today && _usesPhone) {
        // Okumadaki toplam + o andan beri telefonun saydığı (ikisi aynı adımı içermez: artış okumadan sonra).
        final grown = _tracker!.today(now) - phoneAtRead;
        if (grown > 0) value = math.max(value, math.max(hc ?? 0, hist ?? 0) + grown);
      }
      // Gün içinde gösterilen sayı düşmez (bir sonraki okuma gecikmeli kaynağı yeniden yazdığında); ekran yeniden
      // açıldığında da bugün en son bilinenin altında başlamaz.
      if (lastDay == day) value = math.max(value, last ?? 0);
      value = math.max(value, _tracker?.knownToday(now) ?? 0);
      if (!always && value == last) return;
      last = value;
      lastDay = day;
      lastAt = now;
      unawaited(_tracker?.rememberToday(value, now));
      out.add(value);
    }

    Future<void> read({bool refreshPhone = false}) async {
      final now = _clock();
      final day = isoDay(now);
      final ({int? health, int? phone}) r;
      // Sayarın şu anki değeri okumayla birlikte alınır: arka planda atılanlar okumadaki toplamda zaten var, sayarın
      // sonraki adımda gelen değeriyle bir kez daha eklenmesin.
      final counter = phone && refreshPhone ? _recordNow() : null;
      try {
        r = await _read(DateTime(now.year, now.month, now.day), now, health: health);
        await counter;
      } on Object {
        await counter;
        if (!listening) return;
        // Telefon sayarı yoksa eskisi gibi "kullanılamıyor"; varsa onunla devam.
        if (phone) {
          emit();
        } else {
          out.addError(const StepSensorException(denied: false));
        }
        return;
      }
      if (!listening) return;
      // Gün içinde toplam azalmaz: arka planda okuma izni olmayınca ya da okuma yarım kalınca 0 dönebilir.
      int? keep(int? old, int? fresh) =>
          fresh == null ? (readDay == day ? old : null) : math.max(readDay == day ? old ?? 0 : 0, fresh);
      hc = keep(hc, r.health);
      hist = keep(hist, r.phone);
      readDay = day;
      phoneAtRead = _usesPhone ? _tracker!.today(now) : 0;
      // Telefonun sayımına izin yok, sağlık kaynağında da adım yok (çoğunlukla adım yazan kaynak yok ya da Apple Sağlık
      // izni de kapalı): 0'da beklemek yerine izin notu gösterilir; adım gelince not kalkar.
      if (phoneDenied && (hc ?? 0) == 0) {
        out.addError(const StepSensorException(denied: true));
        return;
      }
      emit();
    }

    void onPhone(int raw) {
      final now = _clock();
      _tracker!.record(raw, now, split: !history);
      if (!phoneSeen) {
        phoneSeen = true;
        // İlk okuma hemen (kayıtlı değer zaten bildirildiyse yalnız değiştiyse); sağlık / geçmiş okuması bekleniyorsa
        // yalnız telefonun değeriyle (çoğunlukla 0) bildirilmez, okuma bildirir.
        if (readDay != null || !(health || history)) emit(always: last == null);
        return;
      }
      if (pending != null) return;
      final wait = phoneEvery - now.difference(lastAt);
      if (wait <= Duration.zero) {
        emit(always: false);
      } else {
        pending = Timer(wait, () => emit(always: false));
      }
    }

    void startPolling() {
      poll?.cancel();
      poll = Timer.periodic(interval, (_) => unawaited(read()));
    }

    // Yalnız telefon sayarı: dinleme yeni adımı bekler, arka planda atılanlar için sayar hemen okunur.
    Future<void> readPhoneOnly() async {
      if (await _recordNow() && listening) emit();
    }

    out = StreamController<int>(
      onListen: () {
        if (health || history) {
          unawaited(read(refreshPhone: true));
          startPolling();
        } else {
          unawaited(readPhoneOnly());
        }
        // Arka planda okunmaz (pil; sağlık kaynakları arka planda boş dönebilir); öne gelince hemen okunur.
        lifecycle = AppLifecycleListener(
          onPause: () => poll?.cancel(),
          onResume: () {
            if (health || history) {
              unawaited(read(refreshPhone: true));
              startPolling();
            } else {
              unawaited(readPhoneOnly());
            }
          },
        );
        if (phone) {
          phoneSub = _phoneSteps().listen(
            onPhone,
            // Cihazda adım sayar yok: başka kaynak varsa onunla devam, yoksa "kullanılamıyor".
            onError: (Object _) {
              if (!health && !history) out.addError(const StepSensorException(denied: false));
            },
          );
          // Yalnız telefon sayarı: bazı cihazlar ilk değeri ancak yeni adımda verir; kayıtlı bugünkü değer hemen
          // gösterilir (ekran "adım sayar yok" notuna düşmesin).
          if (!health && !history) {
            first = Timer(Duration.zero, () {
              if (last == null) emit();
            });
          }
        }
      },
      onCancel: () async {
        listening = false;
        poll?.cancel();
        pending?.cancel();
        first?.cancel();
        lifecycle?.dispose();
        await phoneSub?.cancel();
      },
    );
    return out.stream;
  }

  /// İzin istemeden bugünün toplamı (uygulama açılışındaki sessiz bildirim için). İzin daha önce adım ekranında
  /// verilmediyse ya da okunamazsa null: Android'de Health Connect izni sorulur, iOS okuma iznini bildirmez (izinsiz
  /// okuma boş döner). Android'de "Fiziksel etkinlik" izni varsa telefon sayarı da bir kez okunur. Bilgilendirme
  /// onaylanmadıysa ([StepTracker.disclosed]) izin eskiden verilmiş olsa da okunmaz.
  Future<int?> todayTotalSilently() async {
    if (kIsWeb || !_disclosed) return null;
    final phone = await recordPhoneSilently();
    final now = _clock();
    var health = false;
    try {
      await _health.configure();
      health =
          await _health.isHealthConnectAvailable() &&
          (!_android || await _health.hasPermissions(_types, permissions: const [HealthDataAccess.READ]) == true);
    } on Object {
      health = false;
    }
    try {
      final r = await _read(DateTime(now.year, now.month, now.day), now, health: health);
      return _remember(_merge(r.health, r.phone, now), now);
    } on Object {
      return phone ? _remember(_merge(null, null, now), now) : null;
    }
  }

  /// Okunan bugünkü toplamı saklar (adım ekranı açılınca okuma bitmeden gösterilir).
  int? _remember(int? total, DateTime now) {
    if (total != null) unawaited(_tracker?.rememberToday(total, now));
    return total;
  }

  bool get _disclosed => _tracker?.disclosed ?? true;

  Future<bool> _mayReadPhone() async => _usesPhone && _tracker!.consented && await _phonePermission(ask: false);

  /// Telefon sayarının şu anki değerini okuyup kaydeder (dinlemenin tersine yeni adım beklenmez). İzin yoksa, adım
  /// görevi hiç açılmadıysa ya da sayar yanıt vermediyse false.
  Future<bool> _recordNow() async {
    if (!await _mayReadPhone()) return false;
    final raw = await _history.counter();
    if (raw == null) return false;
    await _record(raw);
    return true;
  }

  /// Gece yarısını aşan artış yalnız adım geçmişi yokken bölünür: varken günün gerçek toplamı bilinir.
  Future<void> _record(int raw) async {
    final split = await _history.status() == PhoneStepHistory.unavailable;
    _tracker!.record(raw, _clock(), split: split);
  }

  /// Android'de telefon sayarını izin sormadan bir kez okuyup kaydeder: günün ilk okuması ne kadar erken olursa telefon
  /// sayarı o kadar çok adım bilir. İzin varsa adım geçmişinin kaydını da başlatır (izin bu sürümden önce verildiyse).
  /// İzin yoksa (ya da Android değilse) false.
  ///
  /// Kişi adım görevini hiç açıp izin vermediyse okunmaz: Android 8–9'da bu izin yoktur (hep "verildi"), adımlar onaysız
  /// okunup gönderilirdi.
  Future<bool> recordPhoneSilently() async {
    if (!await _mayReadPhone()) return false;
    await _history.subscribe();
    if (await _recordNow()) return true;
    final reading = Completer<int>();
    StreamSubscription<int>? sub;
    try {
      sub = _phoneSteps().listen(
        (raw) => reading.isCompleted ? null : reading.complete(raw),
        onError: (Object e) => reading.isCompleted ? null : reading.completeError(e),
      );
      await _record(await reading.future.timeout(const Duration(seconds: 3)));
    } on Object {
      // Sayar yok ya da adım ekranı zaten dinliyor (yayın akışında ilk değer yeni adımla gelir): kayıtlı değer geçerli.
    } finally {
      // Sensör dinlemesi bekletilmez (bazı telefonlar ilk değeri ancak yeni adımda verir).
      await sub?.cancel();
    }
    return true;
  }

  @override
  Future<int?> yesterdayTotal() async {
    if (!_disclosed) return null; // açılıştaki sessiz bildirim de buradan okur
    // Günün ilk okuması dünün payını da yazar: dün bir kez bildirildiği için önce okunur.
    await _recordNow();
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    int? total;
    try {
      total = await _total(DateTime(now.year, now.month, now.day - 1), today);
    } on Object {
      total = null;
    }
    // Telefon sayarının dün son okunan değeri (adım geçmişi olmayan telefonlarda).
    final phone = _usesPhone ? _tracker!.yesterday(now) : 0;
    return total == null && phone == 0 ? null : math.max(total ?? 0, phone);
  }

  @override
  Future<int?> todayTotal() async {
    await _recordNow();
    final now = _clock();
    try {
      final r = await _read(DateTime(now.year, now.month, now.day), now);
      return _remember(_merge(r.health, r.phone, now), now);
    } on Object {
      return _remember(_merge(null, null, now), now);
    }
  }

  @override
  Future<List<StepDay>> previousDays(int count) async {
    final now = _clock();
    final days = <StepDay>[];
    for (var i = count; i >= 1; i--) {
      // Takvim günüyle (yaz saati geçişinde 24 saat çıkarmak günü kaydırırdı).
      final from = DateTime(now.year, now.month, now.day - i);
      try {
        // Kayıt yoksa (null) o gün adım yok: bugünün toplamı gibi 0.
        final total = await _total(from, DateTime(now.year, now.month, now.day - i + 1));
        days.add(StepDay(date: from, steps: total ?? 0));
      } on Object {
        // Bir gün okunamadıysa hafta eksik kalır: grafik gün atlamasın, payda küçülmesin diye hiç çizilmez.
        return const [];
      }
    }
    // Hiçbir günde adım yoksa kaynakta geçmiş yok (adımlar telefon sayarından): sıfırlarla dolu bir hafta çizilmez.
    if (days.every((d) => d.steps == 0)) return const [];
    return days;
  }
}

/// Telefonun kendi adım geçmişi: iOS'ta CoreMotion (`ios/Runner/AppDelegate.swift` MotionStepsPlugin, son 7 gün),
/// Android'de Play hizmetlerinin Recording API'si (`StepHistory.kt`, son 10 gün; Play hizmetleri yoksa kullanılamaz).
/// İzin durumu okunabilir (Apple Sağlık'ın tersine).
class PhoneStepHistory {
  const PhoneStepHistory();

  static const iosChannel = MethodChannel('genclik/motion_steps');
  static const androidChannel = MethodChannel('genclik/step_history');

  static const unavailable = -1, notDetermined = 0, restricted = 1, denied = 2, authorized = 3;

  MethodChannel? get _channel => kIsWeb
      ? null
      : switch (defaultTargetPlatform) {
          TargetPlatform.iOS => iosChannel,
          TargetPlatform.android => androidChannel,
          _ => null,
        };

  /// [unavailable] (adım sayar ya da Play hizmetleri yok), [notDetermined] (iOS), [restricted], [denied],
  /// [authorized].
  /// Yanıt gelmezse beklenmez: adım sayımı ve açılıştaki bildirim takılı kalmasın.
  static const _wait = Duration(seconds: 5);

  Future<int> status() async {
    try {
      return await _channel?.invokeMethod<int>('status').timeout(_wait) ?? unavailable;
    } on Object {
      return unavailable;
    }
  }

  /// Android: kaydı başlatır ("Fiziksel etkinlik" izni verildiyse). iOS'ta kayıt hep açık.
  Future<void> subscribe() async {
    if (_channel != androidChannel) return;
    try {
      await androidChannel.invokeMethod<bool>('subscribe').timeout(_wait);
    } on Object {
      // Play hizmetleri yok: telefon sayarıyla devam.
    }
  }

  /// Android: telefon sayarının (TYPE_STEP_COUNTER) şu anki değeri, yeni adım beklemeden; okunamazsa null. Play
  /// hizmetleri gerekmez.
  Future<int?> counter() async {
    if (_channel != androidChannel) return null;
    try {
      return await androidChannel.invokeMethod<int>('counter').timeout(_wait);
    } on Object {
      return null;
    }
  }

  /// Aralığın adım toplamı; izin yoksa ya da okunamazsa null. iOS'ta izin henüz sorulmadıysa sistem sorar (cevap için
  /// daha uzun [timeout] verilir).
  Future<int?> steps(DateTime from, DateTime to, {Duration timeout = _wait}) async {
    try {
      return await _channel
          ?.invokeMethod<int>('steps', {'from': from.millisecondsSinceEpoch, 'to': to.millisecondsSinceEpoch})
          .timeout(timeout);
    } on Object {
      return null;
    }
  }
}

/// `pedometer` paketi: Android TYPE_STEP_COUNTER, iOS CMPedometer.
// Önce hareket/aktivite izni istenir (Android ACTIVITY_RECOGNITION, iOS Motion).
// TODO(varsayım): HealthKit / Health Connect ile gün boyu eşitleme (tasarımdaki "Apple Sağlık") entegrasyonda eklenecek.
class PedometerStepSensor implements StepSensor {
  const PedometerStepSensor();

  @override
  Stream<int> stepsSinceBoot() {
    if (kIsWeb) return Stream.error(const StepSensorException(denied: false));
    return Stream.fromFuture(_ensurePermission()).asyncExpand((granted) {
      if (!granted) return Stream<int>.error(const StepSensorException(denied: true));
      return _stream();
    });
  }

  static Future<bool> _ensurePermission() async {
    // iOS: permission_handler'ın sensör izni derlenmiyor (hep reddedildi döner); Hareket iznini CoreMotion sorar.
    if (defaultTargetPlatform == TargetPlatform.iOS) return true;
    return HealthStepSensor.activityPermission(ask: true);
  }

  static Stream<int> _stream() {
    try {
      return Pedometer.stepCountStream
          .map((e) => e.steps)
          .transform(
            StreamTransformer.fromHandlers(
              handleError: (Object e, st, sink) {
                final denied = e is PlatformException && '${e.code} ${e.message}'.toLowerCase().contains('permission');
                sink.addError(StepSensorException(denied: denied));
              },
            ),
          );
    } on Object {
      return Stream.error(const StepSensorException(denied: false));
    }
  }
}

/// "Açılıştan beri" sayacını günlük adıma çevirir ve cihazda saklar.
/// Uygulama gün içinde ilk açıldığında önceki adımların saati bilinemez: [record] istenirse süreye göre böler.
class StepTracker {
  StepTracker({required String? Function() read, required Future<void> Function(String) write}) : _read = read, _write = write;

  factory StepTracker.cache(CacheStore cache) => StepTracker(read: () => cache.readString(_key), write: (v) => cache.writeString(_key, v));

  static const _key = 'user.steps.tracker';
  final String? Function() _read;
  final Future<void> Function(String) _write;

  /// Ham okumayı kaydeder, bugünün cihaz adımını döndürür. Gün değişince önceki günün son değeri saklanır ([yesterday]).
  ///
  /// Sayar bazı telefonlarda açılıştan beri değil aylardır sayar (Xiaomi'de yüz binler) ve dinleme başlarken bir kez 0
  /// verebilir. Yeniden başlama sanılan bu 0'dan sonraki gerçek değer bugüne eklenirse günde yüz binler görünür
  /// (Xiaomi'de 500 bin göründü). Bu yüzden:
  /// - 0 taban olmaz (gerçek yeniden başlamada da sonraki değer önceki tabandan küçük gelir, o yine eklenir);
  /// - önceki okumadan beri geçen süreye göre olamayacak kadar büyük artış ([maxStepsIn]) ya da günü [maxDailySteps]
  ///   üstüne çıkaran artış adım değildir (sayar başka bir tabandan saymaya başladı): eklenmez, yeni değer taban olur;
  /// - eski sürümün tavanı aşan kaydı bugün sıfırdan sayılır.
  ///
  /// Değer değişmediyse tabanın anı da değişmez: bazı telefonlar dinleme başlayınca önce eski, hemen ardından güncel
  /// değeri verir; aradaki adımlar "bir saniyede binlerce adım" sanılıp atılmasın.
  ///
  /// [split] (telefonda adım geçmişi yok, ör. Google'sız Huawei): önceki okuma önceki bir gündeyse o zamandan beri atılan
  /// adımlar geçen süreye göre günlere bölünür; bugünün payı bugüne, dünün payı düne yazılır (tahmindir). false iken gün
  /// sıfırdan başlar. Telefon arada yeniden başladıysa öncesi bilinmez, bölünmez.
  int record(int raw, DateTime now, {bool split = false}) {
    final today = isoDay(now);
    final midnight = DateTime(now.year, now.month, now.day);
    final yesterdayStart = DateTime(now.year, now.month, now.day - 1);
    // [from]–[now] arasında atılan [step] adımın iki güne düşen payı; bölünemiyorsa sıfır.
    ({int today, int yesterday}) shares(int step, DateTime from) {
      const none = (today: 0, yesterday: 0);
      final span = now.difference(from);
      if (!split || step <= 0 || span <= Duration.zero || step > maxStepsIn(span)) return none;
      int part(DateTime start) => (step * (start.isAfter(from) ? now.difference(start) : span).inMilliseconds / span.inMilliseconds).round();
      final t = part(midnight);
      final y = part(yesterdayStart) - t;
      return t > maxDailySteps || y > maxDailySteps ? none : (today: t, yesterday: y);
    }

    var acc = 0;
    int? last = raw == 0 ? null : raw;
    // Tabanın okunduğu an (artışın süresi buna göre); eski kayıtta yoksa gece yarısı.
    int? at = now.millisecondsSinceEpoch;
    String? prevDay;
    int? prevAcc;
    try {
      final j = jsonDecode(_read() ?? '{}') as Map<String, dynamic>;
      if (j['day'] == today) {
        acc = _sane((j['acc'] as num).toInt()) ?? 0;
        prevDay = j['prevDay'] as String?;
        prevAcc = (j['prevAcc'] as num?)?.toInt();
        final prevAt = (j['at'] as num?)?.toInt();
        if ((j['last'] as num?)?.toInt() case final prev?) {
          final from = prevAt == null ? null : DateTime.fromMillisecondsSinceEpoch(prevAt);
          if (raw == 0 || raw == prev) {
            last = prev;
            at = prevAt;
          } else if (from != null && from.isBefore(midnight)) {
            // Bugünkü ilk okuma dünkü değeri tekrarlamıştı; artış dünden beri.
            final s = shares(raw - prev, from);
            if (acc + s.today <= maxDailySteps) acc += s.today;
            if (s.yesterday > 0) {
              prevAcc = math.min(maxDailySteps, (prevDay == isoDay(yesterdayStart) ? prevAcc ?? 0 : 0) + s.yesterday);
              prevDay = isoDay(yesterdayStart);
            }
          } else {
            final step = raw >= prev ? raw - prev : raw; // raw < prev → cihaz yeniden başladı
            final since = now.difference(
              prevAt == null ? DateTime(now.year, now.month, now.day) : DateTime.fromMillisecondsSinceEpoch(prevAt),
            );
            if (step <= maxStepsIn(since) && acc + step <= maxDailySteps) acc += step;
          }
        }
      } else if (j['day'] case final String day) {
        prevDay = day;
        prevAcc = (j['acc'] as num).toInt();
        final prev = (j['last'] as num?)?.toInt();
        final prevAt = (j['at'] as num?)?.toInt();
        if (split && prev != null && prevAt != null) {
          if (raw == 0 || raw == prev) {
            last = prev;
            at = prevAt;
          } else {
            final s = shares(raw - prev, DateTime.fromMillisecondsSinceEpoch(prevAt));
            acc = s.today;
            if (s.yesterday > 0) {
              prevAcc = math.min(maxDailySteps, (day == isoDay(yesterdayStart) ? _sane(prevAcc) ?? 0 : 0) + s.yesterday);
              prevDay = isoDay(yesterdayStart);
            }
          }
        }
      }
    } on Object {
      acc = 0;
    }
    unawaited(
      _write(
        jsonEncode({
          'day': today,
          'last': ?last,
          'at': ?at,
          'acc': acc,
          'prevDay': ?prevDay,
          'prevAcc': ?prevAcc,
          _yesterdayKey: ?_readAt(_yesterdayKey),
          _consentKey: ?_readAt(_consentKey),
          _disclosureKey: ?_readAt(_disclosureKey),
          _knownKey: ?_readAt(_knownKey),
        }),
      ),
    );
    return acc;
  }

  /// Dün son kaydedilen cihaz adımı (dün okunmadıysa ya da eski sürümün tavanı aşan kaydıysa 0).
  int yesterday(DateTime now) {
    try {
      final j = jsonDecode(_read() ?? '{}') as Map<String, dynamic>;
      final day = isoDay(DateTime(now.year, now.month, now.day - 1));
      if (j['day'] == day) return _sane((j['acc'] as num).toInt()) ?? 0;
      return j['prevDay'] == day ? _sane((j['prevAcc'] as num).toInt()) ?? 0 : 0;
    } on Object {
      return 0;
    }
  }

  static const _yesterdayKey = 'user.steps.yesterday';
  static const _consentKey = 'user.steps.consent';
  static const _disclosureKey = 'user.steps.disclosure';
  static const _knownKey = 'user.steps.known';

  /// Bugün en son okunan günlük toplam (sağlık kaynağı / adım geçmişi / telefon sayarı birleşik): adım ekranı açılınca
  /// okuma bitmeden gösterilir, gösterilen sayı bunun altına düşmez. Gün değişince ya da tavanı aşıyorsa 0.
  int knownToday(DateTime now) {
    final v = _readAt(_knownKey)?.split('|');
    if (v == null || v.length != 2 || v[0] != isoDay(now)) return 0;
    return _sane(int.tryParse(v[1])) ?? 0;
  }

  /// [knownToday]'i günceller (yalnız artarsa; tavanı aşan değer saklanmaz).
  Future<void> rememberToday(int steps, DateTime now) {
    if (_sane(steps) == null || steps <= knownToday(now)) return Future.value();
    return _writeAt(_knownKey, '${isoDay(now)}|$steps');
  }

  /// Kişi adım görevinde telefonun adım sayımına izin verdi (açılıştaki sessiz okumalar için; çıkışta silinir).
  bool get consented => _readAt(_consentKey) != null;
  Future<void> markConsent() => consented ? Future.value() : _writeAt(_consentKey, '1');

  /// Kişi, izinler sorulmadan önce gösterilen bilgilendirmeyi (hangi veri, ne için, nereye gider) okuyup "Devam et" dedi.
  /// Google Play'in sağlık verisi kuralı: bu onay olmadan ne izin istenir ne adım okunur. Çıkışta silinir; aynı telefonda
  /// giriş yapan başka kişiye yeniden gösterilir.
  bool get disclosed => _readAt(_disclosureKey) != null;
  Future<void> markDisclosed() => disclosed ? Future.value() : _writeAt(_disclosureKey, '1');

  /// Dünün son toplamı bugün bildirildi mi (günde bir kez).
  bool yesterdaySent(DateTime now) => _readAt(_yesterdayKey) == isoDay(now);
  Future<void> markYesterdaySent(DateTime now) => _writeAt(_yesterdayKey, isoDay(now));

  String? _readAt(String key) {
    try {
      return (jsonDecode(_read() ?? '{}') as Map<String, dynamic>)[key] as String?;
    } on Object {
      return null;
    }
  }

  Future<void> _writeAt(String key, String value) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(_read() ?? '{}') as Map<String, dynamic>;
    } on Object {
      j = {};
    }
    return _write(jsonEncode({...j, key: value}));
  }

  /// Bugün daha önce kaydedilen cihaz adımı (sensör açılmadan önce gösterim için; eski sürümün tavanı aşan kaydıysa 0).
  int today(DateTime now) {
    try {
      final j = jsonDecode(_read() ?? '{}') as Map<String, dynamic>;
      return j['day'] == isoDay(now) ? _sane((j['acc'] as num).toInt()) ?? 0 : 0;
    } on Object {
      return 0;
    }
  }
}
