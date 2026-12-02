import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/services/cart.dart';
import '../../../data/repositories/application_repository.dart';
import '../../../data/services/cart_payment_launcher.dart';

/// Ödeme denemesinin sonucu (ekrandaki mesaj için).
class PaymentAttempt {
  const PaymentAttempt(this.kind, {this.error, this.message});

  final PaymentOutcome kind;
  final AppException? error;

  /// Sunucunun ödemeyi başlatamama gerekçesi (ör. rezervasyon süresi doldu).
  final String? message;
}

/// Ödeme bekleyen kaydı öder: `odeme/baslat` → tutar sıfırsa doğrudan onay; değilse 3D Secure sayfası dış tarayıcıda
/// açılır ve sonuç yoklanır ([PaymentLauncher]). Başvurularım'daki "Öde" ve ücretli etkinlik başvurusu kullanır.
Future<PaymentAttempt> payRegistration(ApplicationRepository repo, PaymentLauncher launcher, String registrationId) async {
  final r = await repo.pay(registrationId);
  return switch (r) {
    Failure(:final error) => PaymentAttempt(PaymentOutcome.failed, error: error),
    Success(:final data) when data.status == CheckoutStatus.paid => const PaymentAttempt(PaymentOutcome.success),
    Success(:final data) when data.status == CheckoutStatus.pending3ds && data.paymentUrl != null => PaymentAttempt(
      await launcher.open(data.paymentUrl!),
    ),
    Success(:final data) => PaymentAttempt(PaymentOutcome.failed, message: data.message),
  };
}
