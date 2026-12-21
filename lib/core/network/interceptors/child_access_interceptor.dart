import 'package:dio/dio.dart';

import '../child_profile_codes.dart';
import '../token_refresher.dart';

/// Çocuk oturumunda bir isteğin aldığı kısıt 403'ü (`cocuk.veli_gerekli` / `cocuk.izin_kapali`).
class ChildRestriction {
  const ChildRestriction({required this.code, this.permission, required this.method});

  final String code;

  /// `izin` eki (OYUN | BUAN | FIRSAT | HEDIYE); yalnız `izin_kapali`'da.
  final String? permission;

  /// İsteğin HTTP yöntemi (büyük harf).
  final String method;

  bool get permissionOff => code == ChildProfileCodes.permissionOff;
}

/// Çocuk oturumunda bir istek 403 `cocuk.izin_kapali` alırsa (veli bölümü az önce kapattı) [onPermissionOff] çağrılır:
/// erişim (`profil/erisim`) yenilenir, menü ve sekmeler güncellenir. İki kısıt 403'ünün her biri ayrıca
/// [onRestricted]'a gider (site `cocukKisitOlayi.ts`: GET dışı işlemde "Velinin işi" kutusu). Hata olduğu gibi çağırana
/// geçer; oturum kapanmaz.
class ChildAccessInterceptor extends Interceptor {
  ChildAccessInterceptor({required void Function() onPermissionOff, void Function(ChildRestriction r)? onRestricted})
    : _onPermissionOff = onPermissionOff,
      _onRestricted = onRestricted;

  final void Function() _onPermissionOff;
  final void Function(ChildRestriction r)? _onRestricted;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final r = err.response;
    if (r?.statusCode == 403) {
      final code = TokenRefresher.codeOf(r?.data);
      if (code == ChildProfileCodes.permissionOff) _onPermissionOff();
      if (code == ChildProfileCodes.permissionOff || code == ChildProfileCodes.parentRequired) {
        final data = r?.data;
        final permission = data is Map ? data[ChildProfileCodes.permissionExtra] : null;
        _onRestricted?.call(
          ChildRestriction(
            code: code!,
            permission: permission is String ? permission : null,
            method: err.requestOptions.method.toUpperCase(),
          ),
        );
      }
    }
    handler.next(err);
  }
}
