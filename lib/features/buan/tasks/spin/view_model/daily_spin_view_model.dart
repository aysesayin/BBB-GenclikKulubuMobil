import 'dart:async';

import '../../../../../core/base/base_view_model.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/network/api_result.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../data/models/buan_tasks/daily_spin.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../buan_task_events.dart';

enum SpinMode { wheel, shake }

/// E7 · Günlük Şans. Sonuç SUNUCUDA belirlenir; görünüm yalnız [pendingResult]'a
/// dönen animasyonu oynatır ve bitince [onSpinAnimationEnd]'i çağırır.
class DailySpinViewModel extends LoadableViewModel<DailySpinStatus> {
  DailySpinViewModel(this._repo, {DateTime Function()? clock, this.staleRetryDelay = const Duration(seconds: 30)})
    : _clock = clock ?? DateTime.now;

  /// Sunucu hak açılmadığı hâlde geçmiş bir "sonraki hak" anı döndürürse (cihaz saati sunucudan ileri) en çok bu
  /// kadar kez, [staleRetryDelay] arayla yeniden okunur. Geri sayım geçmiş bir anla kurulunca kendisi yüklemez; yoksa
  /// saniyede bir istek atılır, ekran çark/iskelet arasında yanıp sönerdi.
  static const maxStaleRetries = 4;

  final DailySpinRepository _repo;
  final DateTime Function() _clock;
  final Duration staleRetryDelay;

  Timer? _staleRetry;
  int _staleRetries = 0;

  /// Yanıtı belirsiz kalan çevirme (zaman aşımı, 5xx) yeniden denenirken aynı anahtar gönderilir; sunucu kaydettiyse
  /// ikinci kez çevrilmez. Başarıda ya da kesin retde (4xx) sıfırlanır.
  String? _idempotencyKey;

  SpinMode _mode = SpinMode.wheel;
  SpinMode get mode => _mode;

  bool _spinning = false;

  /// İstek gönderildi ya da çark dönüyor.
  bool get spinning => _spinning;

  /// Başarısız çevirmeden sonra hak durumu sunucudan yeniden okunuyor; bu sırada buton pasif.
  bool _syncing = false;

  SpinResult? _pending;

  /// Sunucudan gelen, animasyonu henüz bitmemiş sonuç.
  SpinResult? get pendingResult => _pending;

  SpinResult? _won;

  /// Animasyon bitti → kazanç penceresi gösterilir.
  SpinResult? get revealed => _won;

  AppException? _error;
  AppException? get error => _error;

  DailySpinStatus? get status => state.dataOrNull;
  bool get canSpin => (status?.available ?? false) && !_spinning && !_syncing;

  @override
  Future<ApiResult<DailySpinStatus>> fetch() => _repo.status();

  @override
  Future<void> load() async {
    _staleRetry?.cancel();
    await super.load();
    if (isDisposed) return;
    _retryIfStale();
  }

  /// Hak kapalı ama sonraki hak anı cihaz saatine göre geçmişse yeniden okumayı bir süre sonraya kurar (sınırlı sayıda);
  /// sonraki an ilerideyse ya da hak açıksa sayaç sıfırlanır.
  void _retryIfStale() {
    final s = status;
    if (s == null) return;
    final next = s.nextSpinAt;
    if (s.available || next == null || next.isAfter(_clock())) {
      _staleRetries = 0;
      return;
    }
    if (_staleRetries >= maxStaleRetries) return;
    _staleRetries++;
    _staleRetry?.cancel();
    _staleRetry = Timer(staleRetryDelay, load);
  }

  void setMode(SpinMode m) {
    if (_mode == m || _spinning) return;
    _mode = m;
    notify();
  }

  Future<void> spin() async {
    if (!canSpin) return;
    _spinning = true;
    _error = null;
    notify();
    final key = _idempotencyKey ??= 'spin-${_clock().microsecondsSinceEpoch}';
    final result = await _repo.spin(key);
    if (isDisposed) return;
    switch (result) {
      case Success(:final data):
        _idempotencyKey = null;
        final count = status?.slices.length ?? 0;
        _pending = count == 0 ? data : data.copyWith(sliceIndex: data.sliceIndex.clamp(0, count - 1));
        // Çark bu dilime dönerken buton "Dönüyor…" kalır.
        _mode = SpinMode.wheel;
        // Görev listesi ve bakiye sessizce yenilenir.
        BuanTaskEvents.changed();
        notify();
      case Failure(:final error):
        if (_definite(error)) _idempotencyKey = null;
        _spinning = false;
        _error = error;
        // Hata hemen bildirilir; ardından hak durumu yeniden okunur. Zaman aşımında sunucu çevirmeyi kaydetmiş olabilir
        // (sonraki denemeler 422 `buan.donem_hakki_doldu` döner): buton kapanır, kazanılan tutar kilit metninde görünür.
        _syncing = true;
        notify();
        await _syncStatus();
        if (isDisposed) return;
        _syncing = false;
        notify();
    }
  }

  /// İskelet ve hata ekranı göstermeden hak durumunu okur; okunamazsa (ağ yok, önbellekten dönüş) mevcut içerik kalır.
  Future<void> _syncStatus() async {
    final r = await fetch();
    if (isDisposed) return;
    if (r case Success(:final data, fromCache: false)) {
      state = ViewSuccess(data);
      _retryIfStale();
    }
  }

  /// Sunucunun isteği kesin olarak reddettiği (işlemediği) hatalar; zaman aşımı, 5xx ve okunamayan yanıtta sonuç belirsiz.
  static bool _definite(AppException e) => switch (e) {
    UnauthorizedException() ||
    ForbiddenException() ||
    NotFoundException() ||
    ConflictException() ||
    ValidationException() ||
    RateLimitException() => true,
    ServerException(:final statusCode?) => statusCode >= 400 && statusCode < 500,
    _ => false,
  };

  /// Görünüm, çark animasyonu (veya azaltılmış hareketle anında) bitince çağırır.
  void onSpinAnimationEnd() {
    final r = _pending;
    if (r == null) return;
    _pending = null;
    _won = r;
    _spinning = false;
    final s = status;
    if (s != null) {
      state = ViewSuccess(s.copyWith(available: false, nextSpinAt: r.nextSpinAt ?? s.nextSpinAt, lastAmount: r.amount));
      _retryIfStale();
    } else {
      notify();
    }
  }

  @override
  void dispose() {
    _staleRetry?.cancel();
    super.dispose();
  }

  void dismissResult() {
    _won = null;
    notify();
  }

  void clearError() {
    _error = null;
    notify();
  }
}
