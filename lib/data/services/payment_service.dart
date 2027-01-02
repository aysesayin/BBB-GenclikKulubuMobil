import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/services/payment.dart';
import 'live/mappers/payment_mappers.dart';

/// Kartla ödeme: hizmet bedeli, başlatma (kart yalnız bu isteğin gövdesinde), durum yoklaması.
abstract interface class PaymentService {
  Future<ApiResult<PaymentSummary>> summary(String registrationId);

  /// Aidat ödemesinin ön bilgisi (tutarsız).
  Future<ApiResult<PaymentSummary>> duesInfo();

  /// Ödeme için onaylatılacak metinler; boş liste → onay istenmez.
  Future<ApiResult<List<PaymentConsent>>> consents(PaymentRequest request);

  /// [approvals]: işaretlenen onaylar ([consents], [PaymentSummary.refundTerm]).
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card, {PaymentApprovals approvals = const PaymentApprovals()});

  /// Sporcu aidatı öder; tek çekim, tutarı sunucu seçilen aylardan hesaplar.
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card, {PaymentApprovals approvals = const PaymentApprovals()});
  Future<ApiResult<PaymentState>> status(String paymentId);
}

/// Mock / yerel mod: banka yok; geçerli kartla ödeme hemen tamamlanır (3D adımı atlanır). Tutar çağıranın bildiğidir;
/// onay metinleri mock dosyasından gelir.
class MockPaymentService implements PaymentService {
  const MockPaymentService(this._client);

  final DioClient _client;

  Future<void> _wait() => Future<void>.delayed(ApiConfig.mockLatency);

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) async => const Success(PaymentSummary());

  @override
  Future<ApiResult<PaymentSummary>> duesInfo() async => const Success(PaymentSummary());

  @override
  Future<ApiResult<List<PaymentConsent>>> consents(PaymentRequest request) =>
      _client.get(ApiEndpoints.paymentConsents, parse: PaymentMappers.consents);

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card, {PaymentApprovals approvals = const PaymentApprovals()}) async {
    await _wait();
    return Success(PaymentStart(kind: PaymentStartKind.completed, paymentId: 'mock-$registrationId'));
  }

  @override
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card, {PaymentApprovals approvals = const PaymentApprovals()}) =>
      start('aidat-${target.athleteId}', card, approvals: approvals);

  @override
  Future<ApiResult<PaymentState>> status(String paymentId) async {
    await _wait();
    return const Success(PaymentState.completed);
  }
}
