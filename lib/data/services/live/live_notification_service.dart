import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/cache_store.dart';
import '../../models/notifications/app_notification.dart';
import '../notification_service.dart';
import 'mappers/notification_mappers.dart';

/// Canlı bildirim merkezi: `GET bildirimlerim` (kanal bazlı log), `POST bildirimlerim/tumunu-oku`,
/// `POST bildirimlerim/{id}/okundu`, `GET bildirimlerim/okunmamis-sayisi {sayi}`.
/// Sunucu bu uçları henüz yayımlamamışsa (404) okunanlar [CacheStore]'da yerelde tutulur (`user.` öneki: çıkışta
/// temizlenir); sayı listeden hesaplanır.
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

  @override
  Future<ApiResult<void>> readAll() async {
    final r = await _live.post(LiveEndpoints.notificationsReadAll, parse: Json.ignore);
    if (r case Failure(error: NotFoundException())) return _readAllLocally();
    return r;
  }

  @override
  Future<ApiResult<void>> read(String id) async {
    final r = await _live.post(LiveEndpoints.notificationRead(id), parse: Json.ignore);
    if (r case Failure(error: NotFoundException())) {
      await _cache.writeList(readIdsKey, {..._cache.readList(readIdsKey), id}.toList());
      return const Success(null);
    }
    return r;
  }

  /// Zil rozeti. Önbelleğe yazılmaz: eski sayı çevrimdışıyken rozeti yanıltırdı.
  @override
  Future<ApiResult<int>> unreadCount() async {
    final r = await _live.get(LiveEndpoints.notificationsUnreadCount, parse: (d) => (Json.map(d)['sayi'] as num?)?.toInt() ?? 0);
    if (r case Failure(error: NotFoundException())) return super.unreadCount();
    return r;
  }

  Future<ApiResult<void>> _readAllLocally() async {
    final current = await list();
    final ids = {..._cache.readList(readIdsKey), for (final n in current.dataOrNull ?? const <AppNotification>[]) n.id};
    await _cache.writeList(readIdsKey, ids.toList());
    return const Success(null);
  }
}
