import '../../../../core/network/app_exception.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/profile_photo_check.dart';

/// `profil_gorseli.*` hatalarının metni (sitedeki `hata.profil_gorseli.*` ile aynı söz). Yanıt alınamadıysa sitenin
/// "İstek gönderilemedi" metni; bilinmeyen kod → olağan metin (sunucunun `title`'ı önce). 429'da `Retry-After` eklenir.
String profilePictureErrorText(AppLocalizations l, AppException e) {
  if (e is NetworkException) return l.profilePicErrGeneral;
  final text = switch (e.code) {
    'profil_gorseli.kapali' => l.profilePicErrKapali,
    'profil_gorseli.scope_yetersiz' || 'merkezi_kimlik.yeniden_giris' => l.profilePicErrScopeYetersiz,
    'profil_gorseli.veli_gerekli' => l.profilePicErrVeliGerekli,
    'profil_gorseli.cocuk_bulunamadi' => l.profilePicErrCocukBulunamadi,
    'profil_gorseli.cocuk_bagli_degil' => l.profilePicErrCocukBagliDegil,
    'profil_gorseli.avatar_gerekli' => l.profilePicErrAvatarGerekli,
    'profil_gorseli.avatar_bulunamadi' => l.profilePicErrAvatarBulunamadi,
    'profil_gorseli.yas_siniri' => l.profilePicErrYasSiniri,
    'profil_gorseli.icerik_turu_gecersiz' => l.profilePicErrIcerikTuruGecersiz,
    'profil_gorseli.dosya_gerekli' => l.profilePicErrDosyaGerekli,
    'profil_gorseli.cok_buyuk' => l.profilePicErrCokBuyuk,
    'profil_gorseli.tur_izinsiz' => l.profilePicErrTurIzinsiz,
    'profil_gorseli.cozulemedi' => l.profilePicErrCozulemedi,
    'profil_gorseli.zararli' => l.profilePicErrZararli,
    'profil_gorseli.tarama_yapilamadi' => l.profilePicErrTaramaYapilamadi,
    'profil_gorseli.cakisma' => l.profilePicErrCakisma,
    'profil_gorseli.islem_suruyor' => l.profilePicErrIslemSuruyor,
    'profil_gorseli.idempotency_catisiyor' => l.profilePicErrIdempotencyCatisiyor,
    'profil_gorseli.idempotency_key_gecersiz' => l.profilePicErrIdempotencyKeyGecersiz,
    'profil_gorseli.yogun' => l.profilePicErrYogun,
    'profil_gorseli.cok_sik' => l.profilePicErrCokSik,
    'profil_gorseli.merkez_ulasilamiyor' => l.profilePicErrMerkezUlasilamiyor,
    'profil_gorseli.yapilandirma_hatasi' => l.profilePicErrYapilandirmaHatasi,
    'profil_gorseli.degistirilemedi' => l.profilePicErrDegistirilemedi,
    // Kodsuz 413 (ör. reverse proxy gövde sınırı) da boyut hatasıdır.
    _ when e is ServerException && e.statusCode == 413 => l.profilePicErrCokBuyuk,
    _ => errorMessageFor(l, e),
  };
  return switch (e) {
    RateLimitException(:final retryAfterSeconds?) when retryAfterSeconds > 0 => '$text ${l.profilePicRetryIn(retryAfterSeconds)}',
    _ => text,
  };
}

/// Cihazdaki denetimin metni (sitede de sunucunun aynı hatalarının metni).
String profilePhotoIssueText(AppLocalizations l, ProfilePhotoIssue issue) => switch (issue) {
  ProfilePhotoIssue.size => l.profilePicErrCokBuyuk,
  ProfilePhotoIssue.type => l.profilePicErrTurIzinsiz,
};
