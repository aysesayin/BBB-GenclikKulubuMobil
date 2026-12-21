import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/child_profile_codes.dart';
import '../models/profile/child_access.dart';
import '../models/profile/child_link.dart';
import '../models/profile/child_management.dart';
import '../services/child_management_service.dart';

/// Velinin çocuk yönetimi (sözleşme `mobil-cocuk-profili.md` §6): özet, cihazlar, bekleyen çıkış istekleri, izinler ve
/// PIN. İzin, PIN ve cihazlar iki veli için ortaktır. Yalnız veli token'ıyla çağrılır (çocuk oturumunda bu ekranlar
/// `ChildAccessPolicy` ile kapalıdır).
abstract interface class ChildManagementRepository {
  Future<ApiResult<ChildSummary>> summary(String childId);

  Future<ApiResult<List<ChildLinkedDevice>>> devices(String childId);

  /// Oturum kapanır; çocuğun o cihazdaki access token'ları anında 401 `cocuk.oturum_kapandi` alır.
  Future<ApiResult<void>> removeDevice(String childId, String sessionId);

  Future<ApiResult<List<ChildPendingSignOut>>> signOutRequests(String childId);

  /// Çocuğun o cihazdaki oturumu kapanır. Yanmış/süresi geçmiş istek 404 `cocuk.cikis_istegi_yok`.
  Future<ApiResult<void>> approveSignOut(String childId, String requestId);

  Future<ApiResult<ChildPermissionSettings>> permissions(String childId);

  /// Yalnız [changes] gider; yanıt güncel erişimdir.
  Future<ApiResult<ChildPermissionSettings>> updatePermissions(String childId, Map<ChildPermission, bool> changes);

  /// 4–6 rakam; zayıf PIN 400 `cocuk.pin_gecersiz`.
  Future<ApiResult<void>> setPin(String childId, String pin);
}

/// Hata, çocuk listesinin eskidiğini mi söylüyor (404 `cocuk.bulunamadi`: profil bu velinin değil ya da yok)?
bool isChildNotFound(AppException e) => e is NotFoundException && e.code == ChildProfileCodes.notFound;

class ChildManagementRepositoryImpl implements ChildManagementRepository {
  ChildManagementRepositoryImpl(this._service);

  final ChildManagementService _service;

  @override
  Future<ApiResult<ChildSummary>> summary(String childId) => _service.summary(childId);

  @override
  Future<ApiResult<List<ChildLinkedDevice>>> devices(String childId) => _service.devices(childId);

  @override
  Future<ApiResult<void>> removeDevice(String childId, String sessionId) => _service.removeDevice(childId, sessionId);

  @override
  Future<ApiResult<List<ChildPendingSignOut>>> signOutRequests(String childId) => _service.signOutRequests(childId);

  @override
  Future<ApiResult<void>> approveSignOut(String childId, String requestId) => _service.approveSignOut(childId, requestId);

  @override
  Future<ApiResult<ChildPermissionSettings>> permissions(String childId) => _service.permissions(childId);

  @override
  Future<ApiResult<ChildPermissionSettings>> updatePermissions(String childId, Map<ChildPermission, bool> changes) =>
      _service.updatePermissions(childId, {for (final MapEntry(:key, :value) in changes.entries) key.wire: value});

  @override
  Future<ApiResult<void>> setPin(String childId, String pin) => _service.setPin(childId, pin);
}
