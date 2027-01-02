import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';

/// Gövdesinde oturumun refresh token'ını taşıyan `auth/bursa-hesap/*` yazmaları (telefon / e-posta, fatura adresi).
/// Bu uçlar token'ı değiştirmez.
class BursaHesapSession {
  const BursaHesapSession(this._live, {required Future<String?> Function() refreshToken}) : _refreshToken = refreshToken;

  final DioClient _live;
  final Future<String?> Function() _refreshToken;

  static const staleSession = 'oturum.gecersiz';

  /// Sunucu 401 `oturum.gecersiz`: gövdedeki refresh token bu arada başka bir istekle yenilenmiş (Bursa Hesabı sorunu
  /// değil) → güncel token'la bir kez daha denenir; yine olmazsa oturumun süresi dolmuştur.
  Future<ApiResult<T>> run<T>(Future<ApiResult<T>> Function(String refresh) call) async {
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

  /// `auth/*` çağrıları access token'ı kendisi yenilemez: önce olağan bir oturumlu GET (gerekirse token yenilenir,
  /// refresh token döner), sonra güncel refresh token okunur (`LiveProfileService.addChild` ile aynı sıra).
  Future<String?> _freshRefreshToken() async {
    await _live.get(LiveEndpoints.profile, parse: Json.ignore);
    return _refreshToken();
  }
}
