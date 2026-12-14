import 'dart:async';
import 'dart:math' as math;

import '../../../../../core/base/base_view_model.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/network/api_result.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../data/models/buan/buan_task.dart';
import '../../../../../data/models/buan_tasks/watch_video.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../buan_task_events.dart';

/// E8 · İzle Kazan. İzlenen süre yalnız ön plandayken ve oynatılırken artar; ileri sarma engellenir (bkz.
/// [onPosition]). Her 10 sn'de bir heartbeat, eşik aşılınca `complete` gönderilir; ödülü sunucu verir.
///
/// Canlıda süre sunucuda ölçülür: ilk heartbeat izleme oturumunu açar (`buan/gorevler/{kod}/izleme`) ve oturumun
/// eşiğini döner ([WatchSession]: `gerekenSaniye`, `enErkenTamamlamaAni`). Eşik bunlardan hesaplanır; görevin
/// `izlemeYuzdesi` ([WatchVideo.completeRatio]) yalnız oturum açılmadan önce gösterim ve yedektir. İzleme eşiği
/// dolduğunda sunucunun en erken anı henüz gelmediyse o ana dek beklenir ve kalan süre gösterilir ([completesAt]).
/// `izleme_erken` gelirse de kalan süre (ne kadar olursa olsun) beklenip aynı token'la bir kez yeniden denenir.
///
/// Sunucu oturumu reddederse (`izleme_gecersiz`: başka videoda ya da cihazda yeni oturum başladı; `izleme_suresi_doldu`)
/// hata gösterilmez: heartbeat yeni oturum açar ve tamamlama yeni oturumun en erken anına kurulur (bir kez).
///
/// Canlıda hiç izleme görevi yoksa ([unavailable]) sayfa açık durmaz. Onaya düşen izlemede ([VideoCompleteResult.pending])
/// "+N" bandı ve kutlama yerine "Onay bekliyor" hâli çizilir. Yaş kilitli videoda süre sayılmaz, oturum açılmaz; video
/// serbestçe izlenir (ileri sarma engellenmez).
class WatchEarnViewModel extends LoadableViewModel<WatchVideo> {
  WatchEarnViewModel(this._repo, {this.taskId, this.heartbeatInterval = const Duration(seconds: 10), DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final WatchEarnRepository _repo;

  /// Açılan izleme görevi (canlıda görev kodu); null → ilk yapılabilir video.
  final String? taskId;
  final Duration heartbeatInterval;
  final DateTime Function() _now;

  /// İleri sarma sayılmadan kabul edilen en büyük sıçrama (sn).
  static const seekTolerance = 2.0;

  /// Sunucu kodu: gereken süre dolmadı (`kalanSaniye` ekiyle).
  static const earlyCode = 'buan.izleme_erken';

  /// Sunucu kodları: oturum kullanılamaz (yeni oturum başladı, imza tutmuyor / token ömrü doldu); yenisi açılır.
  static const invalidCode = 'buan.izleme_gecersiz', expiredCode = 'buan.izleme_suresi_doldu';

  Timer? _hb;
  double _watched = 0;
  double _position = 0;
  bool _playing = false;
  bool _foreground = true;
  bool _completing = false;
  bool _completeFailed = false;

  /// Son tamamlama hatası geçici mi (ağ, 5xx, bakım, sunucu süresi henüz dolmadı): heartbeat yeniden dener; kesin
  /// retlerde (4xx) denemez.
  bool _completeRetryable = false;

  /// Heartbeat'in kesin hatası (canlıda oturum açılamadı: günlük sınır, kapalı, görev yok) bir kez gösterilir.
  bool _heartbeatErrorShown = false;

  /// Canlı izleme oturumunun eşiği (ilk başarılı heartbeat'ten).
  WatchSession? _session;

  /// Tamamlamanın bekletildiği an (sunucunun en erken anı ya da `izleme_erken`'in kalan süresi).
  DateTime? _completeAt;
  Timer? _completeTimer;

  /// `izleme_erken` sonrası tek yeniden deneme yapıldı mı.
  bool _earlyRetried = false;

  /// Reddedilen oturumun yerine yenisi açıldı mı (döngü olmasın diye tamamlama başına bir kez).
  bool _sessionRenewed = false;

  /// Reddedilen oturumun yerine yenisi açılıyor: bu sırada oynatıcıdan gelen konum tamamlamayı tetiklemez (yeni token
  /// en erken anı beklenmeden gider, `izleme_erken` alırdı); tamamlama yenileme bitince yeni oturumun en erken anına
  /// kurulur.
  bool _sessionRenewing = false;

  VideoCompleteResult? _completion;
  AppException? _error;

  WatchVideo? get video => state.dataOrNull;
  double get watchedSec => _watched;
  double get positionSec => _position;
  bool get playing => _playing;
  bool get foreground => _foreground;
  bool get completing => _completing;
  VideoCompleteResult? get completion => _completion;
  AppException? get error => _error;
  WatchSession? get session => _session;

  /// Tamamlama sunucunun en erken anını bekliyor: ekran "N sn sonra tamamlanır" der. null → beklenmiyor.
  DateTime? get completesAt => _completeAt;

  /// Yaş sınırı tutmuyor: video izlenebilir ama süre sayılmaz, oturum açılmaz, ödül yok.
  bool get ageLocked => video?.lock == BuanTaskLock.age;

  /// İzleme onaya düştü (bu oturumda ya da daha önce): kutlama ve "+N" yok.
  bool get pendingApproval => (_completion?.pending ?? false) || (_completion == null && (video?.pendingApproval ?? false));

  /// Gereken izleme süresi (sn): oturumun `gerekenSaniye`'si, yoksa video süresi × [WatchVideo.completeRatio].
  double get requiredSec {
    final v = video;
    if (v == null) return 0;
    final server = _session?.requiredSec;
    if (server != null) return math.min(server.toDouble(), v.durationSec.toDouble());
    return v.durationSec * v.completeRatio;
  }

  /// Gösterilen eşik (0–1): oturum açıldıysa sunucunun gereken süresinden, değilse görevin yüzdesinden.
  double get completeRatio {
    final v = video;
    if (v == null) return .9;
    final server = _session?.requiredSec;
    if (server != null && v.durationSec > 0) return (server / v.durationSec).clamp(0.0, 1.0);
    return v.completeRatio;
  }

  double get progress {
    final d = video?.durationSec ?? 0;
    if (video?.completed ?? false) return 1;
    return d <= 0 ? 0 : math.min(1, _watched / d);
  }

  bool get thresholdReached {
    final v = video;
    if (v == null || v.durationSec <= 0) return false;
    return _watched >= requiredSec - 1e-9;
  }

  /// Bu videonun ödülü alındı ya da onaya düştü (bu oturumda ya da daha önce).
  bool get done => _completion != null || (video?.completed ?? false);

  /// Canlıda izleme görevi yok ([UnavailableException]): sayfa açık durmaz ("Yakında" çizilmez).
  bool get unavailable => switch (state) {
    ViewError(:final error, cached: null) => error is UnavailableException || error.code == UnavailableException.liveUnavailableCode,
    _ => false,
  };

  @override
  Future<ApiResult<WatchVideo>> fetch() => _repo.current(taskId: taskId);

  @override
  Future<void> load() async {
    await super.load();
    final v = video;
    if (v != null) {
      _watched = math.max(_watched, v.watchedSec.toDouble());
      _position = _watched;
      notify();
    }
  }

  /// Oynatıcıdan gelen konum. İleri sarılmışsa geri dönülecek saniyeyi döndürür.
  double? onPosition(double sec) {
    if (video == null || done) return null;
    if (ageLocked) {
      // Süre sayılmaz, ödül yok: video izlenebilir, ileri sarma koruması da yok (yoksa her ~2 sn'de başa sarardı).
      _position = sec;
      notify();
      return null;
    }
    if (sec > _watched + seekTolerance) return _watched;
    _position = sec;
    if (_playing && _foreground && sec > _watched) _watched = sec;
    notify();
    if (thresholdReached && !_completing && !_completeFailed && !_sessionRenewing && _completeAt == null) unawaited(complete());
    return null;
  }

  void setPlaying(bool value) {
    if (_playing == value) return;
    _playing = value && _foreground && !done;
    _hb?.cancel();
    if (_playing) {
      // Oynatma başlar başlamaz bildirilir: canlıda sunucu süreyi oturumun açıldığı andan sayar.
      unawaited(heartbeat());
      _hb = Timer.periodic(heartbeatInterval, (_) => heartbeat());
    } else {
      unawaited(heartbeat());
    }
    notify();
  }

  /// Uygulama arka plana geçince süre sayılmaz; görünüm oynatıcıyı da durdurur.
  void setForeground(bool value) {
    _foreground = value;
    if (!value) setPlaying(false);
    notify();
  }

  Future<void> heartbeat() async {
    final v = video;
    if (v == null || done || ageLocked) return;
    // Tamamlama ağ/sunucu hatasıyla düştüyse bir sonraki heartbeat'te yeniden denenir; kesin ret (4xx) tekrar
    // gönderilmez, yoksa video oynadıkça her 10 sn'de aynı hata yeniden gelirdi.
    if (_completeFailed) {
      if (_completeRetryable && thresholdReached) return complete();
      if (!_completeRetryable) return;
    }
    final r = await _repo.heartbeat(v.id, positionSec: _position.round(), watchedSec: _watched.round());
    if (isDisposed) return;
    switch (r) {
      case Success(:final data?):
        _session = data;
        notify();
      case Failure(:final error) when !_transient(error) && !_heartbeatErrorShown:
        _heartbeatErrorShown = true;
        _error = error;
        notify();
      case _:
    }
  }

  /// Geçici hata: ağ, 5xx, bakım, bozuk yanıt.
  static bool _transient(AppException e) =>
      e is NetworkException || e is ServerException || e is MaintenanceException || e is ParseException;

  Future<void> complete() async {
    final v = video;
    if (v == null || done || _completing || _sessionRenewing || ageLocked) return;
    // Sunucunun en erken anı gelmediyse beklenir: istek 422 `izleme_erken` dönerdi.
    final earliest = _session?.earliestCompleteAt;
    if (earliest != null && _now().isBefore(earliest)) {
      _schedule(earliest);
      return;
    }
    _completing = true;
    notify();
    final r = await _repo.complete(v.id, watchedSec: _watched.round());
    if (isDisposed) return;
    _completing = false;
    switch (r) {
      case Success(:final data):
        _completion = data;
        _completeFailed = false;
        _sessionRenewed = false;
        _playing = false;
        _hb?.cancel();
        _clearSchedule();
        // Ödül sunucuda verildi (ya da onaya düştü): liste ve bakiye sessizce yenilenir.
        BuanTaskEvents.changed();
      case Failure(error: ValidationException(code: earlyCode, :final extras)) when !_earlyRetried:
        // Sunucunun saydığı süre dolmadı: kalan süre (ne kadar olursa olsun) beklenip aynı token'la bir kez yeniden
        // denenir; bekleme ekranda geri sayımla görünür, hata gösterilmez.
        _earlyRetried = true;
        final left = _seconds(extras['kalanSaniye']);
        final byServer = left == null ? null : _now().add(Duration(seconds: left));
        final at = [?byServer, ?earliest].fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a) ?? _now();
        _schedule(at);
        return;
      case Failure(error: ValidationException(code: invalidCode || expiredCode)) when !_sessionRenewed:
        // Oturum sunucuda kullanılamaz (servis token'ı bıraktı): hata gösterilmez; heartbeat yeni oturum açar, tamamlama
        // yeni oturumun en erken anına kurulur (izlenen süre zaten eşikte).
        _sessionRenewed = true;
        _sessionRenewing = true;
        _session = null;
        _completeFailed = false;
        _completeRetryable = false;
        _earlyRetried = false;
        _clearSchedule();
        notify();
        try {
          await heartbeat();
        } finally {
          _sessionRenewing = false;
        }
        if (isDisposed) return;
        return complete();
      case Failure(:final error):
        _completeFailed = true;
        // `izleme_erken` (yeniden denemeden sonra da): geçici; sonraki heartbeat'te yeniden denenir.
        _completeRetryable = _transient(error) || (error is ValidationException && error.code == earlyCode);
        _error = error;
    }
    notify();
  }

  static int? _seconds(Object? v) => switch (v) {
    final num n when n >= 0 => n.ceil(),
    final String s => int.tryParse(s),
    _ => null,
  };

  /// [at]'e kadar bekleyip tamamlamayı yeniden çağırır ([at] en erken andan önce olmaz).
  void _schedule(DateTime at) {
    _completeTimer?.cancel();
    _completeAt = at;
    final wait = at.difference(_now());
    _completeTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      _completeTimer = null;
      _completeAt = null;
      if (isDisposed) return;
      unawaited(complete());
    });
    notify();
  }

  void _clearSchedule() {
    _completeTimer?.cancel();
    _completeTimer = null;
    _completeAt = null;
  }

  void clearError() => _error = null;

  @override
  void dispose() {
    _hb?.cancel();
    _completeTimer?.cancel();
    super.dispose();
  }
}
