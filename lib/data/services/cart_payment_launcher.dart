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
  const PaymentResult(this.outcome, {this.message, this.closed = false, this.code});

  final PaymentOutcome outcome;
  final String? message;

  /// Kayıt artık ödeme beklemiyor (ödeme süresi doldu ya da iade kaydı iptal etti, kayıt kapanmış): yeniden ödenemez.
  /// Banka reddi tek başına kaydı kapatmaz: ödeme ekranında başka kartla yeniden denenir.
  final bool closed;

  /// Ekranı kapatan sunucu hatasının kodu (ör. `aidat.odeme_kapali`); yoksa null.
  final String? code;
}

/// Ödeme bekleyen kaydı (ya da aidatı) öder: kart formu + 3D Secure ekranı açılır, sonuç kesinleşince döner.
abstract interface class PaymentLauncher {
  Future<PaymentResult> pay(PaymentRequest request);
}
