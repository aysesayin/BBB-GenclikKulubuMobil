import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/auth/auth_session.dart';
import '../../models/profile/child_link.dart';
import '../child_link_service.dart';
import 'mappers/child_link_mapper.dart';
import 'mappers/profile_mappers.dart';

/// Canlı cihaz bağlama (sözleşme `mobil-cocuk-profili.md` §3).
///
/// - `bagla` anonimdir: istek `Authorization` ile giderse 409 `cocuk.oturum_acik` döner (kod yanmaz). Çağıran önce
///   oturumu kapatır; misafirde güvenli depoda jeton olmadığından başlık eklenmez.
/// - `ata` gövdesindeki `refreshToken` gönderim anında saklı jetonla yeniden yazılır (`LiveTokenInterceptor`,
///   `cocuk-oturumu/*`): istek öncesi yenileme jetonu döndürse de velinin bu cihazdaki oturumu tanınır.
/// - Yanıtlar API önbelleğine yazılmaz.
class LiveChildLinkService extends ChildLinkService {
  LiveChildLinkService(this._live) : super(_live);

  final DioClient _live;

  @override
  Future<ApiResult<ChildConsentText>> consentText() =>
      _live.get(LiveEndpoints.childConsentText, parse: (d) => ChildLinkMapper.consentText(Json.map(d)));

  @override
  Future<ApiResult<ChildLinkCode>> createLinkCode({required String childId, required String consentTextId}) => _live.post(
    LiveEndpoints.childLinkCode(childId),
    body: {'veliBeyani': true, 'onayMetniId': consentTextId},
    parse: (d) => ChildLinkMapper.linkCode(Json.map(d)),
  );

  @override
  Future<ApiResult<ChildSessionTokens>> link({
    required String code,
    String? linkId,
    required String deviceType,
    required String deviceName,
  }) => _live.post(
    LiveEndpoints.childLink,
    body: {'kod': code, 'baglamaId': ?linkId, 'cihazTipi': deviceType, 'cihazAdi': deviceName},
    parse: (d) => ChildLinkMapper.tokens(Json.map(d)),
  );

  @override
  Future<ApiResult<ChildSessionTokens>> assign({
    required String childId,
    required String refreshToken,
    required String consentTextId,
  }) => _live.post(
    LiveEndpoints.childAssign,
    body: {'cocukId': childId, 'refreshToken': refreshToken, 'cihazAdi': null, 'veliBeyani': true, 'onayMetniId': consentTextId},
    parse: (d) => ChildLinkMapper.tokens(Json.map(d)),
  );

  /// `GET profil` → `VatandasDto {id, ad, soyad, avatarUrl}` (girişteki gibi yalnız oturum başlığı için).
  @override
  Future<ApiResult<AuthUser>> currentUser() => _live.get(
    LiveEndpoints.profile,
    parse: (d) {
      final j = Json.map(d);
      return AuthUser(
        id: '${j['id'] ?? ''}',
        firstName: '${j['ad'] ?? ''}',
        lastName: '${j['soyad'] ?? ''}',
        avatarUrl: ProfileMappers.avatarUrl(j['avatarUrl']),
      );
    },
  );
}
