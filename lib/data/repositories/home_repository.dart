import '../../core/network/api_result.dart';
import '../models/home/home_feed.dart';
import '../services/home_service.dart';

abstract interface class HomeRepository {
  /// Keşfet akışı. Ağ hatasında önbellek varsa `Success(fromCache: true)`.
  Future<ApiResult<HomeFeed>> fetchHome();

  /// Akışı Keşfet açılmadan ister (açılış animasyonu sürerken); sonraki [fetchHome] bu yanıtı bekler.
  void prefetch();
}

class HomeRepositoryImpl implements HomeRepository {
  HomeRepositoryImpl(this._service, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final HomeService _service;
  final DateTime Function() _now;

  /// Önceden istenen akış bundan eskiyse kullanılmaz, yeniden istenir.
  static const prefetchMaxAge = Duration(seconds: 30);

  Future<ApiResult<HomeFeed>>? _early;
  DateTime _earlyAt = DateTime(0);

  @override
  void prefetch() {
    _early = _service.home();
    _earlyAt = _now();
  }

  /// Önceden istenmiş akış varsa (tek sefer, en çok [prefetchMaxAge] önce) onu döner; yoksa yeni istek.
  @override
  Future<ApiResult<HomeFeed>> fetchHome() {
    final early = _early;
    _early = null;
    if (early != null && _now().difference(_earlyAt) < prefetchMaxAge) return early;
    return _service.home();
  }
}
