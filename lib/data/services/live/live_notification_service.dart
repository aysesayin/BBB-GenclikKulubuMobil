import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/cache_store.dart';
import '../../models/notifications/app_notification.dart';
import '../notification_service.dart';
import 'mappers/notification_mappers.dart';

/// Canlı bildirim merkezi: `GET bildirimlerim` (kanal bazlı log), `POST bildirimlerim/okundu {bildirimIdler: []}`
/// (boş liste = tüm okunmamışlar). Uç henüz yayında değilse (404) okunanlar [CacheStore] içinde yerelde tutulur
/// (`user.` öneki: çıkışta temizlenir) — davranış gerilemez.
class LiveNotificationService extends NotificationService {
  LiveNotificationService(super.live, {required CacheStore cache}) : _live = live, _cache = cache;

  final DioClient _live;
  final CacheStore _cache;

  static const readIdsKey = 'user.notifications.readIds';

  /// Kategori filtresi canlıda yok → istemcide uygulanır.
  @override
  Future<ApiResult<List<AppNotification>>> list({NotificationCategory? category}) async {
    final read = _cache.readList(readIdsKey).toSet();
    // Bildirim alanı `UYGULAMA_ICI` kanalıdır; push kopyaları (`kanal: PUSH`) listelenmez. İstemci süzgeci de kalır.
    final r = await _live.get(
      LiveEndpoints.notifications,
      query: const {'kanal': 'UYGULAMA_ICI', 'sayfa': 1, 'boyut': 50},
      parse: (d) =>
          NotificationMappers.preferInApp(Json.list(d, (j) => j)).map((j) => NotificationMappers.notification(j, readIds: read)).toList(),
      cacheKey: 'notifications',
    );
    if (category == null) return r;
    return r.map((items) => items.where((n) => n.category == category).toList());
  }

  /// Sunucuda toplu okundu; 404 (uç yayında değil) → yerel işaretleme.
  @override
  Future<ApiResult<void>> readAll() async {
    final r = await _live.post(LiveEndpoints.notificationsRead, body: const {'bildirimIdler': <String>[]}, parse: Json.ignore);
    if (r case Failure(error: NotFoundException())) return _readAllLocally();
    return r;
  }

  /// Tek bildirim: `POST bildirimlerim/{id}/okundu`; 404 (uç yayında değil) → yerel işaretleme.
  @override
  Future<ApiResult<void>> read(String id) async {
    final r = await _live.post(LiveEndpoints.notificationRead(id), parse: Json.ignore);
    if (r case Failure(error: NotFoundException())) {
      await _cache.writeList(readIdsKey, {..._cache.readList(readIdsKey), id}.toList());
      return const Success(null);
    }
    return r;
  }

  Future<ApiResult<void>> _readAllLocally() async {
    final current = await _live.get(LiveEndpoints.notifications, parse: (d) => Json.list(d, (j) => j), cacheKey: 'notifications');
    final ids = {
      ..._cache.readList(readIdsKey),
      for (final j in current.dataOrNull ?? const <Map<String, dynamic>>[])
        if (j['bildirimId'] != null) j['bildirimId'].toString(),
    };
    await _cache.writeList(readIdsKey, ids.toList());
    return const Success(null);
  }
}
