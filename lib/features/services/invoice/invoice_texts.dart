import '../../../core/network/app_exception.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// `fatura_adresi.*` ve `efatura.*` kodlarının uygulamadaki karşılığı. Sunucu iletisi siteye göre yazıldığından
/// ("siteden ekle") kod bilinince uygulamanın kendi metni gösterilir.
String invoiceErrorFor(AppLocalizations l, AppException e) => switch (e.code) {
  'fatura_adresi.merkez_ulasilamiyor' => l.fatAdrErrUnreachable,
  'fatura_adresi.cok_sik' => switch (e) {
    RateLimitException(retryAfterSeconds: final s?) when s > 0 => '${l.fatAdrErrTooOften} ${l.fatAdrErrWait(s)}',
    _ => l.fatAdrErrTooOften,
  },
  'fatura_adresi.yas_siniri' => l.fatAdrErrAge,
  'fatura_adresi.isleniyor' => l.fatAdrErrBusy,
  'fatura_adresi.kaydedilemedi' => l.fatAdrErrSave,
  'efatura.belge_yok' => l.fatNotIssued,
  'efatura.pdf_hazir_degil' => l.fatPdfNotReady,
  'efatura.pdf_okunamadi' => l.fatPdfUnreadable,
  _ => errorMessageFor(l, e),
};
