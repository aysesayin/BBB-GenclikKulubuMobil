import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/firm/firm.dart';
import '../firm_service.dart';
import 'mappers/firm_mappers.dart';

/// Canlı firma paneli (`firma/*`, FirmaController). Hiçbiri önbelleğe alınmaz (sunucu `no-store`): QR ve kullanımlar
/// anlık, yetkililik geri alınabilir.
class LiveFirmService extends FirmService {
  const LiveFirmService(this._live);

  final DioClient _live;

  @override
  Future<ApiResult<List<FirmSummary>>> memberships() =>
      _live.get(LiveEndpoints.firmMemberships, parse: (d) => Json.list(d, FirmMappers.summary));

  /// Yetkili değil / firma pasif → 404 `firma.bulunamadi`.
  @override
  Future<ApiResult<FirmPanel>> panel(String firmId) =>
      _live.get(LiveEndpoints.firmPanel(firmId), parse: (d) => FirmMappers.panel(Json.map(d)));

  /// 30 sn'lik pencere; fırsat yayında değil → 404 `firsat.bulunamadi`, QR anahtarı yok → 503 `firsat.qr_kapali`.
  @override
  Future<ApiResult<FirmQr>> qr(String firmId, String offerId) =>
      _live.get(LiveEndpoints.firmQr(firmId, offerId), parse: (d) => FirmMappers.qr(Json.map(d)));

  @override
  Future<ApiResult<List<FirmUsage>>> usages(String firmId) =>
      _live.get(LiveEndpoints.firmUsages(firmId), parse: (d) => Json.list(d, FirmMappers.usage));

  /// Kod yok → 404 `firsat.kod_bulunamadi`; yedek kodda fırsat seçilmeli → 422 `firsat.firsat_secilmeli`.
  @override
  Future<ApiResult<FirmCodeCheck>> verifyLegacyCode(String firmId, {required String code, String? offerId}) => _live.post(
    LiveEndpoints.firmLegacyCodeVerify(firmId),
    body: {'kod': code, 'firsatId': ?offerId},
    parse: (d) => FirmMappers.codeCheck(Json.map(d)),
  );

  /// Kullanılmış / süresi dolmuş → 422 `firsat.kod_kullanilamaz`.
  @override
  Future<ApiResult<FirmCodeCheck>> useLegacyCode(String firmId, {required String code, String? offerId}) => _live.post(
    LiveEndpoints.firmLegacyCodeUse(firmId),
    body: {'kod': code, 'firsatId': ?offerId},
    parse: (d) => FirmMappers.codeCheck(Json.map(d)),
  );

  /// Geçersiz → 404 `firma.davet_gecersiz`, süresi dolmuş (72 sa) → 422 `firma.davet_suresi_doldu`.
  @override
  Future<ApiResult<FirmInvite>> inviteInfo(String code) =>
      _live.post(LiveEndpoints.firmInviteInfo, body: {'kod': code}, parse: (d) => FirmMappers.invite(Json.map(d)));

  /// Zaten yetkili → 409 `firma.zaten_yetkili`. Bağlantı tek kullanımlıktır.
  @override
  Future<ApiResult<FirmSummary>> acceptInvite(String code) =>
      _live.post(LiveEndpoints.firmInviteAccept, body: {'kod': code}, parse: (d) => FirmMappers.accepted(Json.map(d)));
}
