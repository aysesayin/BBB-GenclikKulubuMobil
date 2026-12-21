import 'app_exception.dart';

/// Çocuk profili (18 yaş altı, jetonda `profil=COCUK`) hata kodları (sözleşme `mobil-cocuk-profili.md` §8).
///
/// 403'ler oturum reddi değildir: kullanıcı çıkışa düşmez (`TokenRefresher.rejectingCodes` dışında kalır); ekran yalnız
/// kısa bir açıklama gösterir. 401'ler ([sessionClosed], [profileExpired]) düz 401 gibi işlenir (bir kez yenileme,
/// olmazsa çıkış); giriş ekranı nedenini söyler ([signOutReasons]).
abstract final class ChildProfileCodes {
  /// 403: uç veliye ait, işlemi veli yapar.
  static const parentRequired = 'cocuk.veli_gerekli';

  /// 403: bölüm veli ya da kurum izniyle kapalı; hangi bölüm olduğu [permissionExtra] ekinde. Görülünce erişim yenilenir.
  static const permissionOff = 'cocuk.izin_kapali';

  /// 401: 18 yaşını doldurdu (`token-yenile` reddi); yeni giriş yetişkin oturumu açar.
  static const profileExpired = 'cocuk.profil_sona_erdi';

  /// 401: veli (ya da kurum yöneticisi) bu cihazı kaldırdı; bir kez yenilenir, olmazsa giriş.
  static const sessionClosed = 'cocuk.oturum_kapandi';

  /// 403: düz çıkış reddedildi; PIN/veli onayı ekranı gerekir (B2).
  static const logoutApprovalRequired = 'cocuk.cikis_onayi_gerekli';

  /// 422: bağlama ya da çıkış kodu geçersiz (yanlış, süresi dolmuş ya da kullanılmış).
  static const codeInvalid = 'cocuk.kod_gecersiz';

  /// 422: bağlama deneme sınırı (kod, IP ya da küresel).
  static const attemptsExceeded = 'cocuk.deneme_asildi';

  /// 409: `bagla` açık oturumla geldi; önce çıkış.
  static const sessionOpen = 'cocuk.oturum_acik';

  /// 409: çocuğun cihaz sınırı dolu; ekler [deviceLimitExtra], [devicesExtra].
  static const deviceLimit = 'cocuk.cihaz_siniri';

  /// 422: yanlış PIN; ek [remainingAttemptsExtra].
  static const pinWrong = 'cocuk.pin_hatali';

  /// 422: PIN kilitli; ek [lockedUntilExtra] (UTC).
  static const pinLocked = 'cocuk.pin_kilitli';

  /// 422: veli PIN belirlemedi; yalnız "Velimden iste".
  static const pinNotSet = 'cocuk.pin_tanimsiz';

  /// 400: veli zayıf PIN girdi (aynı ya da ardışık rakamlar).
  static const pinInvalid = 'cocuk.pin_gecersiz';

  /// 400: bilinmeyen izin adı.
  static const permissionInvalid = 'cocuk.izin_gecersiz';

  /// 404: çıkış isteği yok, yandı ya da süresi doldu.
  static const logoutRequestMissing = 'cocuk.cikis_istegi_yok';

  /// 422: profilin Bursa Hesabı bilgisi yok; önce "Çocukları yenile".
  static const centralAccountRequired = 'cocuk.merkez_hesabi_gerekli';

  /// 422: çocuk 18 yaşında.
  static const adult = 'cocuk.resit';

  /// 422: veli beyanı ya da güncel metin onayı gerekli; ekler [consentTextIdExtra], [consentVersionExtra].
  static const declarationRequired = 'cocuk.beyan_gerekli';

  /// 404/422: kurum aydınlatma metnini yayımlamadı; özellik kapalı (düğme gizlenir).
  static const disclosureMissing = 'cocuk.aydinlatma_yok';

  /// 400: "ata"da velinin refresh token'ı geçersiz.
  static const parentSessionInvalid = 'cocuk.veli_oturumu_gecersiz';

  /// 404: profil bu velinin değil ya da yok.
  static const notFound = 'cocuk.bulunamadi';

  /// §8'deki bütün kodlar (sözleşme denetimi testi bununla karşılaştırır).
  static const all = {
    parentRequired,
    permissionOff,
    profileExpired,
    sessionClosed,
    logoutApprovalRequired,
    codeInvalid,
    attemptsExceeded,
    sessionOpen,
    deviceLimit,
    pinWrong,
    pinLocked,
    pinNotSet,
    pinInvalid,
    permissionInvalid,
    logoutRequestMissing,
    centralAccountRequired,
    adult,
    declarationRequired,
    disclosureMissing,
    parentSessionInvalid,
    notFound,
  };

  /// Oturumu kapatan ve giriş ekranında nedeni söylenen 401 kodları.
  static const signOutReasons = {sessionClosed, profileExpired};

  /// Yerel neden (sunucu kodu değil, [all] dışında): çocuk profilden PIN ya da veli onayıyla çıktı; giriş ekranı
  /// "Profilden çıkıldı." der (site `/cocuk-girisi?neden=cikis`).
  static const leftProfile = 'yerel.profilden_cikildi';

  /// Problem eki adları.
  static const permissionExtra = 'izin'; // OYUN | BUAN | FIRSAT | HEDIYE
  static const remainingAttemptsExtra = 'kalanDeneme';
  static const lockedUntilExtra = 'kilitBitis';
  static const deviceLimitExtra = 'cihazSiniri';
  static const devicesExtra = 'cihazlar';
  static const consentTextIdExtra = 'onayMetniId';
  static const consentVersionExtra = 'surum';

  /// Hata, ekranın kısa açıklamayla karşıladığı iki 403 kodundan biri mi?
  static bool matches(AppException e) => e is ForbiddenException && (e.code == parentRequired || e.code == permissionOff);

  /// Düz çıkış (`auth/cikis`, `auth/bursa-hesap/cikis`) 403 [logoutApprovalRequired] aldı mı?
  static bool isLogoutApprovalRequired(AppException e) => e is ForbiddenException && e.code == logoutApprovalRequired;
}

/// Kişinin istediği düz çıkış sunucuda 403 `cocuk.cikis_onayi_gerekli` aldı: oturum veli bağlamış çocuk oturumudur,
/// çıkış PIN ya da veli onayı ekranından yapılır. Uzak çıkış (`SessionController.setRemoteSignOut`) bunu fırlatır;
/// `signOutEverywhere` yerel oturumu **silmez**.
class ChildLogoutApprovalRequired implements Exception {
  const ChildLogoutApprovalRequired();

  @override
  String toString() => 'ChildLogoutApprovalRequired';
}
