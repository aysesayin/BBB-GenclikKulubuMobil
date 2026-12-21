import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/child_access.dart';
import '../../models/profile/child_sign_out.dart';
import '../child_profile_service.dart';
import 'mappers/child_access_mapper.dart';

/// Canlı: `GET profil/erisim` (çocuk ve yetişkin; sözleşme `mobil-cocuk-profili.md` §4) ve çocuğun çıkışı (§5). Erişim
/// API önbelleğine yazılmaz (son bilinen değeri `ChildAccessController` kişiye bağlı tutar). B3–B4 uçları (bağlama,
/// veli yönetimi) bu servise eklenir.
///
/// Çıkış uçlarının gövdesindeki `refreshToken` gönderim anında saklı token'la yeniden yazılır (`LiveTokenInterceptor`):
/// istek öncesi yenileme token'ı döndürse de bu cihaz tanınır.
class LiveChildProfileService extends ChildProfileService {
  LiveChildProfileService(this._live) : super(_live);

  final DioClient _live;

  @override
  Future<ApiResult<ChildAccess>> access() =>
      _live.get(LiveEndpoints.profileAccess, parse: (d) => ChildAccessMapper.fromJson(Json.map(d)));

  @override
  Future<ApiResult<void>> signOutWithPin({required String refreshToken, required String pin}) =>
      _live.post(LiveEndpoints.childSignOut, body: {'refreshToken': refreshToken, 'pin': pin}, parse: Json.ignore);

  @override
  Future<ApiResult<ChildSignOutRequest>> requestSignOut({required String refreshToken}) => _live.post(
    LiveEndpoints.childSignOutRequest,
    body: {'refreshToken': refreshToken},
    parse: (d) => ChildSignOutMapper.request(Json.map(d)),
  );

  @override
  Future<ApiResult<ChildSignOutRequest>> signOutRequestStatus(String requestId) => _live.get(
    LiveEndpoints.childSignOutRequestStatus(requestId),
    parse: (d) => ChildSignOutMapper.request(Json.map(d)),
  );

  @override
  Future<ApiResult<void>> signOutWithCode({required String requestId, required String refreshToken, required String code}) =>
      _live.post(
        LiveEndpoints.childSignOutRequestCode(requestId),
        body: {'refreshToken': refreshToken, 'kod': code},
        parse: Json.ignore,
      );
}
