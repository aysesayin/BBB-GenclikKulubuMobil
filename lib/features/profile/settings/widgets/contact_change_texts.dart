import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/live_contact_flow.dart';

/// `profil_degisim.*` hatalarının metni (sitedeki `hata.profil_degisim.*` ile aynı söz). Bilinmeyen kod → olağan metin.
///
/// Sitedeki gibi ekler cümleye eklenir: `kalanDeneme`, `beklemeBitis` (yerel saat) ve 429'un `tekrarDeneSaniye`'si.
String contactChangeErrorText(AppLocalizations l, AppException e) {
  final text = switch (ContactChangeCodes.reason(e)) {
    'telefon_gecersiz' => l.contactErrPhoneInvalid,
    'telefon_ayni' => l.contactErrPhoneSame,
    'telefon_baska_hesapta' => l.contactErrPhoneTaken,
    'telefon_mevcut_yok' => l.contactErrPhoneMissing,
    'beklemede' => l.contactErrWaiting,
    'totp_gerekli' => l.contactErrTotpRequired,
    'totp_gecersiz' => l.contactErrTotpInvalid,
    'scope_yetersiz' => l.contactErrScope,
    'degistirilemedi' => l.contactErrFailed,
    'cok_sik' => l.contactErrTooOften,
    'kapali' => l.contactErrClosed,
    'merkez_ulasilamiyor' => l.contactErrCentralDown,
    'yapilandirma_hatasi' => l.contactErrConfig,
    'kod_gecersiz' => l.contactErrCodeInvalid,
    'kod_suresi_doldu' => l.contactErrCodeExpired,
    'deneme_hakki_bitti' => l.contactErrNoTries,
    'talep_gecersiz' => l.contactErrRequestExpired,
    'kod_gerekli' => l.contactErrCodeRequired,
    'eposta_gecersiz' => l.contactErrEmailInvalid,
    'eposta_ayni' => l.contactErrEmailSame,
    'eposta_baska_hesapta' => l.contactErrEmailTaken,
    'eposta_gonderilemedi' => l.contactErrEmailNotSent,
    'bekleyen_yok' => l.contactErrNoPending,
    'merkez_hesabi_yok' => l.contactErrNotLinked,
    'idempotency_key_gecersiz' => l.contactErrBadRequest,
    _ when e.code == ContactChangeCodes.relogin => l.contactErrScope,
    _ when e is UnauthorizedException => l.contactErrSessionExpired,
    // Merkezin telefonu değişti ama numara GK'de başka kişide (`merkezi_kimlik.telefon_baska_hesapta`).
    _ when e.code == 'merkezi_kimlik.telefon_baska_hesapta' => l.contactErrPhoneTaken,
    _ => errorMessageFor(l, e),
  };
  final until = ContactChangeCodes.waitUntil(e)?.toLocal();
  final tries = ContactChangeCodes.remainingTries(e);
  return [
    text,
    if (tries != null) l.contactChgRemainingTries(tries),
    if (until != null) l.contactChgWaitUntil(Fmt.fullDate(until, l.localeName), Fmt.time(until, l.localeName)),
    if (e case RateLimitException(:final retryAfterSeconds?) when retryAfterSeconds > 0) l.contactChgRetryIn(retryAfterSeconds),
  ].join(' ');
}

/// Alanın altındaki metin: yerel doğrulama sorunu ya da bu alana düşen sunucu hatası.
String? contactFieldError(AppLocalizations l, LiveContactFlow vm, ContactField field) {
  final issue = vm.issueOf(field);
  if (issue != null) {
    return switch (field) {
      ContactField.phone || ContactField.email => validationText(l, issue),
      _ => l.contactErrCodeRequired,
    };
  }
  final error = vm.error;
  return error != null && vm.errorFields.contains(field) ? contactChangeErrorText(l, error) : null;
}

/// Genel uyarı (alana bağlanmayan sunucu hatası).
String? contactGeneralError(AppLocalizations l, LiveContactFlow vm) {
  final error = vm.error;
  return error != null && vm.errorFields.isEmpty ? contactChangeErrorText(l, error) : null;
}

