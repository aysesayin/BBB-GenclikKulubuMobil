import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/cache_store.dart';
import '../../models/notifications/app_notification.dart';
import '../notification_service.dart';
import 'mappers/notification_mappers.dart';

/// Canlı bildirim merkezi: `GET bildirimlerim` (kanal bazlı log). Sunucuda "okundu" / "tümünü okundu say"
/// ucu yok → okunanlar [CacheStore] içinde yerelde tutulur (`user.` öneki: çıkışta temizlenir).
class LiveNotificationService extends NotificationService {
  LiveNotificationService(super.live, {required CacheStore cache}) : _live = live, _cache = cache;

  final DioClient _live;
  final CacheStore _cache;

  static const readIdsKey = 'user.notifications.readIds';

  /// Kategori filtresi canlıda yok → istemcide uygulanır.
  @override
  Future<ApiResult<List<AppNotification>>> list({NotificationCategory? category}) async {
    final read = _cache.readList(readIdsKey).toSet();
    final r = await _live.get(
      LiveEndpoints.notifications,
      parse: (d) =>
          NotificationMappers.preferInApp(Json.list(d, (j) => j)).map((j) => NotificationMappers.notification(j, readIds: read)).toList(),
      cacheKey: 'notifications',
    );
    if (category == null) return r;
    return r.map((items) => items.where((n) => n.category == category).toList());
  }

  /// Sunucu ucu yok: o anki listedeki tüm kimlikler yerelde "okundu" olarak saklanır.
  // TODO(varsayım): backend ekibinden `POST bildirimlerim/okundu` (tek / toplu) ucu istenecek.
  @override
  Future<ApiResult<void>> readAll() async {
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
