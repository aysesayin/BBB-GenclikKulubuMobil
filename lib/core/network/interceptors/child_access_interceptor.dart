import 'package:dio/dio.dart';

import '../child_profile_codes.dart';
import '../token_refresher.dart';

/// Çocuk oturumunda bir istek 403 `cocuk.izin_kapali` alırsa (veli bölümü az önce kapattı) [onPermissionOff] çağrılır:
/// erişim (`profil/erisim`) yenilenir, menü ve sekmeler güncellenir. Hata olduğu gibi çağırana geçer; oturum kapanmaz.
class ChildAccessInterceptor extends Interceptor {
  ChildAccessInterceptor({required void Function() onPermissionOff}) : _onPermissionOff = onPermissionOff;

  final void Function() _onPermissionOff;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final r = err.response;
    if (r?.statusCode == 403 && TokenRefresher.codeOf(r?.data) == ChildProfileCodes.permissionOff) _onPermissionOff();
    handler.next(err);
  }
}
