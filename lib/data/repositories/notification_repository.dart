import '../../core/network/api_result.dart';
import '../models/notifications/app_notification.dart';
import '../services/notification_service.dart';

abstract interface class NotificationRepository {
  Future<ApiResult<List<AppNotification>>> list({NotificationCategory? category});
  Future<ApiResult<void>> readAll();

  /// Tek bildirim okundu (satır açılınca).
  Future<ApiResult<void>> read(String id);

  /// Zil rozetindeki okunmamış sayısı.
  Future<ApiResult<int>> unreadCount();
}

class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl(this._service);

  final NotificationService _service;

  @override
  Future<ApiResult<List<AppNotification>>> list({NotificationCategory? category}) => _service.list(category: category);

  @override
  Future<ApiResult<void>> readAll() => _service.readAll();

  @override
  Future<ApiResult<void>> read(String id) => _service.read(id);

  @override
  Future<ApiResult<int>> unreadCount() => _service.unreadCount();
}
