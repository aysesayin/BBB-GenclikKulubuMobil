import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/services/cart.dart';
import '../../../data/models/services/payment.dart';
import '../../../data/repositories/application_repository.dart';
import '../../../data/services/cart_payment_launcher.dart';

/// Ödeme denemesinin sonucu (ekrandaki mesaj için).
class PaymentAttempt {
  const PaymentAttempt(this.kind, {this.error, this.message, this.closed = false});

  PaymentAttempt.of(PaymentResult r) : this(r.outcome, message: r.message, closed: r.closed);

  final PaymentOutcome kind;
  final AppException? error;

  /// Sunucunun ya da ödeme ekranının gerekçesi (ör. rezervasyon süresi doldu, banka reddetti).
  final String? message;

  /// Kayıt kapandı (ödeme süresi doldu / iade): Başvurularım'dan yeniden ödenemez ([PaymentResult.closed]).
  final bool closed;
}

/// Ödeme bekleyen kaydı öder: hazırlık (canlıda hizmet bedeli; indirimle ücretsize düştüyse kartsız onay), sonra
/// kart + 3D Secure ekranı ([PaymentLauncher]). Başvurularım'daki "Öde" ve ücretli etkinlik başvurusu kullanır.
/// [step]/[steps]: aynı başvuruda birden çok kayıt sırayla ödeniyorsa (veli eşliği) ekranda sıra. [summary]: ekranın
/// üstündeki kayıt özeti (kimin için, dönem, seans). [programId]: ödeme onay metinlerinin programı.
Future<PaymentAttempt> payRegistration(
  ApplicationRepository repo,
  PaymentLauncher launcher,
  String registrationId, {
  String? title,
  int step = 1,
  int steps = 1,
  RegistrationSummary? summary,
  String? programId,
}) async {
  final r = await repo.pay(registrationId);
  return switch (r) {
    Failure(:final error) => PaymentAttempt(PaymentOutcome.failed, error: error),
    Success(:final data) when data.status == CheckoutStatus.paid => const PaymentAttempt(PaymentOutcome.success),
    Success(:final data) when data.status == CheckoutStatus.pending3ds => PaymentAttempt.of(
      await launcher.pay(
        PaymentRequest(
          registrationId: data.orderId,
          amount: data.amount,
          balanceDeduction: data.balanceDeduction,
          title: title,
          step: step,
          steps: steps,
          summary: summary,
          programId: programId,
        ),
      ),
    ),
    Success(:final data) => PaymentAttempt(PaymentOutcome.failed, message: data.message),
  };
}
