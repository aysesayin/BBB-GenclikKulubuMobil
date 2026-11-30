import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';

/// Canlı cihaz (push) token kaydı: `POST cihazlar/token {platform, token, uygulamaSurumu}` / `DELETE cihazlar/token {token}`.
///
/// Uygulamada henüz FCM/APNs entegrasyonu yok → DI'ya bağlanmadı; push altyapısı geldiğinde girişte
/// [registerToken], çıkışta [unregisterToken] çağrılır. Uç sunucuda yoksa 404 olduğu gibi döner (çağıran yok sayar).
class LiveDeviceService {
  LiveDeviceService(this._live);

  final DioClient _live;

  /// [platform]: `ANDROID` | `IOS`.
  Future<ApiResult<void>> registerToken({required String platform, required String token, required String appVersion}) =>
      _live.post(LiveEndpoints.deviceToken, body: {'platform': platform, 'token': token, 'uygulamaSurumu': appVersion}, parse: Json.ignore);

  Future<ApiResult<void>> unregisterToken(String token) => _live.delete(LiveEndpoints.deviceToken, body: {'token': token}, parse: Json.ignore);
}
