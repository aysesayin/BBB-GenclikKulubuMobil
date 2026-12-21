import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/child_link.dart';
import '../../models/profile/child_management.dart';
import '../child_management_service.dart';
import 'mappers/child_management_mapper.dart';

/// Canlı veli yönetimi (sözleşme `mobil-cocuk-profili.md` §6). Başka velinin profil satırı ya da yok olan profil 404
/// `cocuk.bulunamadi`; çocuk token'ı 403 `cocuk.veli_gerekli`. Yanıtlar API önbelleğine yazılmaz (anlık durum).
class LiveChildManagementService extends ChildManagementService {
  LiveChildManagementService(this._live) : super(_live);

  final DioClient _live;

  @override
  Future<ApiResult<ChildSummary>> summary(String childId) =>
      _live.get(LiveEndpoints.childSummary(childId), parse: (d) => ChildManagementMapper.summary(Json.map(d)));

  @override
  Future<ApiResult<List<ChildLinkedDevice>>> devices(String childId) =>
      _live.get(LiveEndpoints.childDevices(childId), parse: ChildManagementMapper.devices);

  @override
  Future<ApiResult<void>> removeDevice(String childId, String sessionId) =>
      _live.delete(LiveEndpoints.childDevice(childId, sessionId), parse: Json.ignore);

  @override
  Future<ApiResult<List<ChildPendingSignOut>>> signOutRequests(String childId) =>
      _live.get(LiveEndpoints.childSignOutRequests(childId), parse: ChildManagementMapper.signOutRequests);

  @override
  Future<ApiResult<void>> approveSignOut(String childId, String requestId) =>
      _live.post(LiveEndpoints.childSignOutApprove(childId, requestId), parse: Json.ignore);

  @override
  Future<ApiResult<ChildPermissionSettings>> permissions(String childId) =>
      _live.get(LiveEndpoints.childPermissions(childId), parse: (d) => ChildManagementMapper.access(Json.map(d)));

  @override
  Future<ApiResult<ChildPermissionSettings>> updatePermissions(String childId, Map<String, bool> changes) => _live.put(
    LiveEndpoints.childPermissions(childId),
    body: {'izinler': changes},
    parse: (d) => ChildManagementMapper.access(Json.map(d)),
  );

  @override
  Future<ApiResult<void>> setPin(String childId, String pin) =>
      _live.put(LiveEndpoints.childPin(childId), body: {'pin': pin}, parse: Json.ignore);
}
