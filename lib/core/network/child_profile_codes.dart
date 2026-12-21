import 'app_exception.dart';

/// Çocuk profili (18 yaş altı, jetonda `profil=COCUK`) 403 kodları. Bunlar oturum reddi değildir: kullanıcı çıkışa
/// düşmez (`TokenRefresher.rejectingCodes` dışında kalır); ekran yalnız kısa bir açıklama gösterir.
abstract final class ChildProfileCodes {
  /// Uç veliye ait: işlemi veli yapar.
  static const parentRequired = 'cocuk.veli_gerekli';

  /// Bölüm veli izniyle kapalı; hangi bölüm olduğu [permissionExtra] ekinde.
  static const permissionOff = 'cocuk.izin_kapali';

  /// Problem eki adı: `OYUN` | `BUAN` | `FIRSAT` | `HEDIYE`.
  static const permissionExtra = 'izin';

  /// Hata bu iki koddan biri mi (yalnız 403)?
  static bool matches(AppException e) => e is ForbiddenException && (e.code == parentRequired || e.code == permissionOff);
}
