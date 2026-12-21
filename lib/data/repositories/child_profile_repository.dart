import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/storage/secure_storage.dart';
import '../models/profile/child_access.dart';
import '../models/profile/child_sign_out.dart';
import '../services/child_profile_service.dart';

/// Çocuk profili verisi. B1: oturumun erişimi; B2: çocuğun çıkışı (PIN ya da veli onayı). Cihaz bağlama (B3) ve veli
/// yönetimi (B4) buraya eklenir.
///
/// Çıkış uçları bu cihazın refresh token'ını ister; token yoksa (oturum zaten kapalı) istek atılmaz,
/// [UnauthorizedException] `oturum.gecersiz` döner (sunucunun aynı durumdaki yanıtı).
abstract interface class ChildProfileRepository {
  /// Oturumun profili ve açık bölümleri. Hatayı olduğu gibi döner; yetişkin varsayımı `ChildAccessController`'dadır.
  Future<ApiResult<ChildAccess>> access();

  /// PIN ile çıkış → başarıda oturum sunucuda kapandı (yerel oturumu çağıran siler).
  Future<ApiResult<void>> signOutWithPin(String pin);

  /// "Velimden iste" (aynı cihaz yeniden isterse aynı istek).
  Future<ApiResult<ChildSignOutRequest>> requestSignOut();

  Future<ApiResult<ChildSignOutRequest>> signOutRequestStatus(String requestId);

  /// Velinin söylediği 6 haneli kod → başarıda oturum sunucuda kapandı.
  Future<ApiResult<void>> signOutWithCode(String requestId, String code);
}

class ChildProfileRepositoryImpl implements ChildProfileRepository {
  ChildProfileRepositoryImpl(this._service, {required SecureStorage secure}) : _secure = secure;

  final ChildProfileService _service;
  final SecureStorage _secure;

  static const sessionInvalidCode = 'oturum.gecersiz';

  @override
  Future<ApiResult<ChildAccess>> access() => _service.access();

  Future<ApiResult<T>> _withRefresh<T>(Future<ApiResult<T>> Function(String refreshToken) call) async {
    final refresh = await _secure.refreshToken;
    if (refresh == null || refresh.isEmpty) return const Failure(UnauthorizedException(code: sessionInvalidCode));
    return call(refresh);
  }

  @override
  Future<ApiResult<void>> signOutWithPin(String pin) =>
      _withRefresh((t) => _service.signOutWithPin(refreshToken: t, pin: pin));

  @override
  Future<ApiResult<ChildSignOutRequest>> requestSignOut() => _withRefresh((t) => _service.requestSignOut(refreshToken: t));

  @override
  Future<ApiResult<ChildSignOutRequest>> signOutRequestStatus(String requestId) => _service.signOutRequestStatus(requestId);

  @override
  Future<ApiResult<void>> signOutWithCode(String requestId, String code) =>
      _withRefresh((t) => _service.signOutWithCode(requestId: requestId, refreshToken: t, code: code));
}
