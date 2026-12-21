import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/interceptors/live_token_interceptor.dart';

/// Canlı cihaz (push) token kaydı: `POST cihazlar/token {platform, token, uygulamaSurumu}` / `DELETE cihazlar/token {token}`.
///
/// Token sunucuda bu cihazın oturumuna bağlanır: kayıt "bu oturum"u yenileme jetonuyla tanır (`X-Mevcut-Refresh-Token`;
/// değeri [LiveTokenInterceptor] gönderim anında yazar). Çıkışta oturum kapanınca push da kendiliğinden durur.
///
/// Push servisi (FirebasePushService, bkz. locator) girişte ve token yenilenince
/// [registerToken], çıkışta [unregisterToken] çağrılır. Uç sunucuda yoksa 404 olduğu gibi döner (çağıran yok sayar).
class LiveDeviceService {
  LiveDeviceService(this._live);

  final DioClient _live;

  /// [platform]: `ANDROID` | `IOS`. [currentRefreshToken]: oturum az önce değiştiyse (çocuk profili "ata") yeni
  /// oturumun refresh token'ı; [LiveTokenInterceptor] gönderim anında yine saklı jetonla yazar (ikisi aynıdır).
  Future<ApiResult<void>> registerToken({
    required String platform,
    required String token,
    required String appVersion,
    String? currentRefreshToken,
  }) =>
      _live.post(
        LiveEndpoints.deviceToken,
        body: {'platform': platform, 'token': token, 'uygulamaSurumu': appVersion},
        headers: {LiveTokenInterceptor.currentRefreshHeader: currentRefreshToken ?? ''},
        parse: Json.ignore,
      );

  Future<ApiResult<void>> unregisterToken(String token) => _live.delete(LiveEndpoints.deviceToken, body: {'token': token}, parse: Json.ignore);
}
