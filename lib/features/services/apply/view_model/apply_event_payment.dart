import '../../../../data/models/events/event_detail.dart';
import '../../../../data/models/services/registration_summary.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../payment/registration_payment.dart';

/// Ücretli etkinlik: kayıt oluştu ama yer süreli bloke edildi (`paymentPending`) → ödeme hemen başlatılır.
/// Başarılıysa sonuç `applied`; sonuç gelmediyse `paymentProcessing`; ödeme süresi dolduysa `paymentFailed` (kayıt
/// iptal, yer bırakıldı; banka reddi ödeme ekranında yeniden denenir); ödeme yapılamadıysa `paymentPending` kalır (gerekçe [EventApplyResult.message]) ve
/// kullanıcı Başvurularım'dan öder. Veli eşliğinde velinin kendi kaydı da ödeme bekleyebilir: kayıtlar sırayla
/// ödenir; biri ödenmezse sonuç `paymentPending` kalır (süre dolunca sunucu ikisini birlikte iptal eder).
/// [summaryOf]: `i`. ödemenin ([count] ödemeden) ekranın üstündeki özeti (kimin için, dönem, seans).
Future<EventApplyResult> payEventIfNeeded(
  ApplicationRepository applications,
  PaymentLauncher payment,
  EventApplyResult r, {
  String? title,
  String? programId,
  RegistrationSummary? Function(int i, int count)? summaryOf,
}) async {
  final id = r.registrationId;
  if (r.status != 'paymentPending' || id == null) return r;
  final ids = [id, ...r.moreRegistrationIds];
  for (var i = 0; i < ids.length; i++) {
    final attempt = await payRegistration(
      applications,
      payment,
      ids[i],
      title: title,
      step: i + 1,
      steps: ids.length,
      summary: summaryOf?.call(i, ids.length),
      programId: programId,
    );
    if (attempt.kind == PaymentOutcome.success) continue;
    return switch (attempt.kind) {
      PaymentOutcome.pending when i == ids.length - 1 => r.copyWith(status: 'paymentProcessing', message: null),
      PaymentOutcome.failed when attempt.closed => r.copyWith(status: 'paymentFailed', message: attempt.message),
      PaymentOutcome.failed => r.copyWith(message: attempt.message),
      // Ödemeden çıkıldı ya da sonucu beklenen ödemeden sonra ödenecek kayıt kaldı: yer süre dolana kadar
      // ayrılı; Başvurularım'dan ödenir.
      _ => r,
    };
  }
  // Ayırma bilgisi ("yer 15 dk ayrıldı") ödeme tamamlanınca anlamını yitirir.
  return r.copyWith(status: 'applied', message: null);
}
