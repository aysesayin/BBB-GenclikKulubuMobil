import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/contact_change.dart';

/// Canlı telefon/e-posta değişimi: `auth/bursa-hesap/profil/{telefon,eposta}/degisim*` (site ile aynı uçlar).
/// Gövde oturumun refresh token'ını taşır; `Idempotency-Key` her gönderimde çağıranın key'idir (yanıt gelmeden
/// tekrarlanan istek aynı key'le gider, sunucu aynı yanıtı döner).
class LiveContactChangeService {
  LiveContactChangeService(this._live, {required Future<String?> Function() refreshToken}) : _refreshToken = refreshToken;

  final DioClient _live;
  final Future<String?> Function() _refreshToken;

  Future<ApiResult<PhoneChangeStart>> startPhone(String newPhone, {required String key}) => _post(
    LiveEndpoints.phoneChangeStart,
    key: key,
    body: {'yeniTelefon': newPhone},
    parse: (d) => PhoneChangeStart.fromJson(Json.map(d)),
  );

  Future<ApiResult<void>> completePhone({
    required String newPhone,
    required PhoneChangeStart start,
    required String oldCode,
    required String newCode,
    String? totp,
    required String key,
  }) => _post(
    LiveEndpoints.phoneChangeComplete,
    key: key,
    body: {
      'yeniTelefon': newPhone,
      'eskiTalepId': start.oldRequestId,
      'eskiKod': oldCode,
      'yeniTalepId': start.newRequestId,
      'yeniKod': newCode,
      'totpKodu': ?totp,
    },
    parse: Json.ignore,
  );

  Future<ApiResult<EmailChangeStart>> startEmail({required String key}) =>
      _post(LiveEndpoints.emailChange, key: key, body: const {}, parse: (d) => EmailChangeStart.fromJson(Json.map(d)));

  Future<ApiResult<EmailChangePending>> submitEmail({
    required String requestId,
    required String code,
    required String newEmail,
    String? totp,
    required String key,
  }) => _post(
    LiveEndpoints.emailChangeSubmit,
    key: key,
    body: {'dogrulamaTalebiId': requestId, 'kod': code, 'yeniEposta': newEmail, 'totpKodu': ?totp},
    parse: (d) => EmailChangePending.fromJson(Json.map(d)),
  );

  Future<ApiResult<void>> verifyEmail(String code, {required String key}) =>
      _post(LiveEndpoints.emailChangeVerify, key: key, body: {'kod': code}, parse: Json.ignore);

  /// Bekleyen e-posta değişikliğini iptal eder (bekleyen yoksa da başarılı).
  Future<ApiResult<void>> cancelEmail() =>
      _withRefresh((refresh) => _live.delete(LiveEndpoints.emailChange, body: {'refreshToken': refresh}, parse: Json.ignore));

  Future<ApiResult<T>> _post<T>(String path, {required String key, required Map<String, Object?> body, required JsonParser<T> parse}) =>
      _withRefresh((refresh) => _live.post(path, body: {'refreshToken': refresh, ...body}, headers: {'Idempotency-Key': key}, parse: parse));

  /// Sunucu 401 `oturum.gecersiz`: gövdedeki refresh token bu arada başka bir istekle yenilenmiş (Bursa Hesabı sorunu
  /// değil) → güncel token'la bir kez daha denenir; yine olmazsa oturumun süresi dolmuştur.
  Future<ApiResult<T>> _withRefresh<T>(Future<ApiResult<T>> Function(String refresh) call) async {
    for (var attempt = 0; ; attempt++) {
      final refresh = await _freshRefreshToken();
      if (refresh == null) return const Failure(UnauthorizedException(code: staleSession));
      final result = await call(refresh);
      final stale = switch (result) {
        Failure(error: UnauthorizedException(code: staleSession)) => true,
        _ => false,
      };
      if (attempt == 0 && stale) continue;
      return result;
    }
  }

  static const staleSession = 'oturum.gecersiz';

  /// `auth/*` çağrıları access token'ı kendisi yenilemez: önce olağan bir oturumlu GET (gerekirse token yenilenir,
  /// refresh token döner), sonra güncel refresh token okunur (`LiveProfileService.addChild` ile aynı sıra).
  Future<String?> _freshRefreshToken() async {
    await _live.get(LiveEndpoints.profile, parse: Json.ignore);
    return _refreshToken();
  }
}
