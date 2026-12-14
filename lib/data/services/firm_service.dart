import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../models/firm/firm.dart';

/// Firma paneli (iş ortağı yetkilisi): kasada dönen QR, günün kullanımları, eski kod, davet. Mock'ta firma yetkiliği
/// yok: liste boş (giriş görünmez), diğer uçlar "yakında". Canlısı [LiveFirmService].
class FirmService {
  const FirmService();

  static const _soon = Failure<Never>(UnavailableException());

  Future<ApiResult<List<FirmSummary>>> memberships() async => const Success(<FirmSummary>[]);
  Future<ApiResult<FirmPanel>> panel(String firmId) async => _soon;
  Future<ApiResult<FirmQr>> qr(String firmId, String offerId) async => _soon;
  Future<ApiResult<List<FirmUsage>>> usages(String firmId) async => _soon;
  Future<ApiResult<FirmCodeCheck>> verifyLegacyCode(String firmId, {required String code, String? offerId}) async => _soon;
  Future<ApiResult<FirmCodeCheck>> useLegacyCode(String firmId, {required String code, String? offerId}) async => _soon;
  Future<ApiResult<FirmInvite>> inviteInfo(String code) async => _soon;
  Future<ApiResult<FirmSummary>> acceptInvite(String code) async => _soon;
}
