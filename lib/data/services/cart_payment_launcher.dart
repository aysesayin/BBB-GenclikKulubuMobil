import '../models/services/payment.dart';

enum PaymentOutcome {
  success,

  /// Sonuç henüz kesinleşmedi (banka yanıtı gecikti); Başvurularım'da görünür.
  pending,
  failed,

  /// Kullanıcı ödemeden çıktı; kayıt süresi dolana kadar ödeme bekler.
  cancelled,
}

/// Ödeme ekranının sonucu. [message]: kesin başarısızlıkta kullanıcıya gösterilecek gerekçe.
class PaymentResult {
  const PaymentResult(this.outcome, {this.message, this.closed = false});

  final PaymentOutcome outcome;
  final String? message;

  /// Kayıt artık ödeme beklemiyor (banka reddi ya da iade kaydı iptal etti, kayıt kapanmış): yeniden ödenemez.
  final bool closed;
}

/// Ödeme bekleyen kaydı öder: kart formu + 3D Secure ekranı açılır, sonuç kesinleşince döner.
abstract interface class PaymentLauncher {
  Future<PaymentResult> pay(PaymentRequest request);
}
