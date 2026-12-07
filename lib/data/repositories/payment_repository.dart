import '../../core/network/api_result.dart';
import '../models/services/payment.dart';
import '../services/payment_service.dart';

/// Kartla ödeme (sepet, Başvurularım "Öde", ücretli etkinlik başvurusu).
abstract interface class PaymentRepository {
  /// Ödenecek tutar (sunucudaki hizmet bedeli). Kayıt artık ödeme beklemiyorsa `NotFoundException`.
  Future<ApiResult<PaymentSummary>> summary(String registrationId);

  /// Ödemeyi başlatır; tek çekim (taksit yok).
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card);
  Future<ApiResult<PaymentStatus>> status(String paymentId);
}

class PaymentRepositoryImpl implements PaymentRepository {
  PaymentRepositoryImpl(this._service);

  final PaymentService _service;

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) => _service.summary(registrationId);

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card) => _service.start(registrationId, card);

  @override
  Future<ApiResult<PaymentStatus>> status(String paymentId) => _service.status(paymentId);
}
