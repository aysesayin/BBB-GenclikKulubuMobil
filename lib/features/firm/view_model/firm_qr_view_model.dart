import 'dart:async';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/firm/firm.dart';
import '../../../data/repositories/firm_repository.dart';

/// Kasada gösterilen dönen QR. Kalan süre sunucunun iki saatinin farkından (`sonAn − sunucuAni`) ve yanıtın geldiği
/// andan hesaplanır: cihaz saati kaymış olsa da doğru sayar. Süre dolunca kendiliğinden yenilenir; ağ hatasında
/// [retryEvery]'de bir yeniden dener, kalıcı hatada (404, 503 `firsat.qr_kapali`) durur. Arka planda sayaç durur ([setActive]).
class FirmQrViewModel extends LoadableViewModel<FirmQr> {
  FirmQrViewModel(
    this._repo, {
    required this.firmId,
    required this.offerId,
    DateTime Function()? clock,
    this.autoTick = true,
    this.retryEvery = const Duration(seconds: 5),
  }) : _now = clock ?? DateTime.now;

  final FirmRepository _repo;
  final String firmId, offerId;
  final DateTime Function() _now;
  final bool autoTick;
  final Duration retryEvery;

  Timer? _timer;
  DateTime? _receivedAt, _attemptAt;
  bool _loading = false, _active = true;

  @override
  Future<ApiResult<FirmQr>> fetch() async {
    _loading = true;
    _attemptAt = _now();
    final r = await _repo.qr(firmId, offerId);
    _loading = false;
    if (r is Success) _receivedAt = _now();
    return r;
  }

  /// İlk QR'ı alır ve saniyelik sayacı başlatır.
  Future<void> start() async {
    _startTimer();
    await load();
  }

  void _startTimer() {
    if (autoTick && _active) _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  /// Uygulama ön planda değilken sayaç durur: arka planda QR yenileme isteği gitmez, pil harcanmaz. Dönünce hemen
  /// bir tik atılır: süre arada dolduysa QR beklemeden yenilenir, dolmadıysa sayaç güncellenir.
  void setActive(bool value) {
    if (value == _active || isDisposed) return;
    _active = value;
    _timer?.cancel();
    _timer = null;
    if (!value) return;
    _startTimer();
    tick();
  }

  Duration get _validFor {
    final qr = state.dataOrNull;
    if (qr == null) return Duration.zero;
    final d = qr.expiresAt.difference(qr.serverNow);
    return d > Duration.zero ? d : Duration(seconds: qr.refreshSeconds);
  }

  /// Yenilemeye kalan saniye (yukarı yuvarlanır, 0'ın altına inmez).
  int get secondsLeft {
    final at = _receivedAt;
    if (at == null || state.dataOrNull == null) return 0;
    final left = _validFor - _now().difference(at);
    return left <= Duration.zero ? 0 : (left.inMilliseconds / 1000).ceil();
  }

  /// Halka için 0–1.
  double get ringValue {
    final total = _validFor.inSeconds;
    return total <= 0 ? 0 : (secondsLeft / total).clamp(0.0, 1.0);
  }

  static bool _permanent(AppException e) => e is NotFoundException || e is MaintenanceException || e is ForbiddenException;

  /// Saniyede bir: sayacı günceller, süre dolduysa yeniler.
  void tick() {
    if (isDisposed || _loading) return;
    switch (state) {
      case ViewSuccess() when secondsLeft <= 0:
        unawaited(load());
      case ViewError(:final error) when !_permanent(error):
        final at = _attemptAt;
        if (at == null || _now().difference(at) >= retryEvery) unawaited(load());
      default:
        notify();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
