import '../../core/network/api_result.dart';
import '../models/services/payment.dart';
import '../services/payment_service.dart';

/// Kartla ödeme (sepet, Başvurularım "Öde", ücretli etkinlik başvurusu, sporcu aidatı).
abstract interface class PaymentRepository {
  /// Ödenecek tutar (sunucudaki hizmet bedeli). Kayıt artık ödeme beklemiyorsa `NotFoundException`.
  Future<ApiResult<PaymentSummary>> summary(String registrationId);

  /// Ödemeyi başlatır; tek çekim (taksit yok). Redden sonra yeniden deneme aynı kayıtla yapılır; durum yanıttaki
  /// (yeni olabilir) `odemeId` ile sorulur. 3D'siz POS reddi 422 `odeme.red_*`; süre dolduysa `kayit.rezervasyon_doldu`.
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card);

  /// Sporcu aidatı öder. Aidat ödemesi kapalıysa hata kodu `aidat.odeme_kapali`.
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card);

  /// Durum + banka reddi; reddedildiyse yer [PaymentState.holdUntil]'e kadar tutulur, aynı kayıtla yeniden denenir.
  Future<ApiResult<PaymentState>> status(String paymentId);
}

class PaymentRepositoryImpl implements PaymentRepository {
  PaymentRepositoryImpl(this._service);

  final PaymentService _service;

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) => _service.summary(registrationId);

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card) => _service.start(registrationId, card);

  @override
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card) => _service.startDues(target, card);

  @override
  Future<ApiResult<PaymentState>> status(String paymentId) => _service.status(paymentId);
}
