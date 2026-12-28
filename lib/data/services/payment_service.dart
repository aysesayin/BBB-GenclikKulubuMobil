import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../models/services/payment.dart';

/// Kartla ödeme: hizmet bedeli, başlatma (kart yalnız bu isteğin gövdesinde), durum yoklaması.
abstract interface class PaymentService {
  Future<ApiResult<PaymentSummary>> summary(String registrationId);
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card);

  /// Sporcu aidatı öder; tek çekim, tutarı sunucu seçilen aylardan hesaplar.
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card);
  Future<ApiResult<PaymentState>> status(String paymentId);
}

/// Mock / yerel mod: banka yok; geçerli kartla ödeme hemen tamamlanır (3D adımı atlanır). Tutar çağıranın bildiğidir.
class MockPaymentService implements PaymentService {
  const MockPaymentService();

  Future<void> _wait() => Future<void>.delayed(ApiConfig.mockLatency);

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) async => const Success(PaymentSummary());

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card) async {
    await _wait();
    return Success(PaymentStart(kind: PaymentStartKind.completed, paymentId: 'mock-$registrationId'));
  }

  @override
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card) => start('aidat-${target.athleteId}', card);

  @override
  Future<ApiResult<PaymentState>> status(String paymentId) async {
    await _wait();
    return const Success(PaymentState.completed);
  }
}
