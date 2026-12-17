import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../../core/theme/app_icon_controller.dart';
import '../../core/theme/brand_colors.dart';
import '../models/app/app_config.dart';

/// Uzak veri kaynağı: sistem uç noktaları.
class AppService {
  AppService(this._client);

  final DioClient _client;

  /// Yapılandırma gelmeden önce kullanılan değerler.
  AppConfig get defaults => const AppConfig();

  Future<ApiResult<AppConfig>> config() =>
      _client.get(ApiEndpoints.appConfig, parse: (d) => AppConfig.fromJson(Json.map(d)), cacheKey: 'appConfig');

  /// Yasal metin (KVKK, Açık Rıza, Kayıt Şartları…) — panelden yönetilir.
  Future<ApiResult<String>> legalText(String key) =>
      _client.get(ApiEndpoints.legalText(key), parse: (d) => Json.map(d)['body'] as String, cacheKey: 'legal.$key');

  /// Site (panel) tema renkleri. Mock'ta site teması yok: uygulama kendi paletinde kalır.
  Future<ApiResult<BrandColors>> siteTheme() async => const Success(BrandColors.none);

  /// Panelde seçilen uygulama ikonu. Mock'ta panel yok: normal ikon.
  Future<ApiResult<AppIconChoice>> siteAppIcon() async => const Success(AppIconChoice.standard);
}
