import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/payment_repository.dart';

/// Elle yönetilen ödeme deposu: yanıtlar alanlardan, durum yoklaması kuyruktan (boşsa `pending`).
class FakePaymentRepository implements PaymentRepository {
  ApiResult<PaymentSummary> summaryResult = const Success(PaymentSummary(amount: 120));
  ApiResult<PaymentStart> startResult = const Success(
    PaymentStart(kind: PaymentStartKind.bankForm, paymentId: 'p1', attemptNo: 'GK1', pageKey: 'anahtar-1'),
  );
  /// Sıradaki yanıt; son yanıt tekrarlanır.
  List<ApiResult<List<PaymentConsent>>> consentResults = [const Success([])];
  final consentRequests = <PaymentRequest>[];

  /// Başlatma isteklerinde giden `onayMetniIdler` (kayıt ve aidat).
  final sentConsentIds = <List<String>>[];

  final statuses = <ApiResult<PaymentState>>[];

  final summaries = <String>[];
  final starts = <(String, CardInput)>[];
  final duesStarts = <(DuesTarget, CardInput)>[];
  final statusChecks = <String>[];

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) async {
    summaries.add(registrationId);
    return summaryResult;
  }

  @override
  Future<ApiResult<List<PaymentConsent>>> consents(PaymentRequest request) async {
    consentRequests.add(request);
    return consentResults.length > 1 ? consentResults.removeAt(0) : consentResults.single;
  }

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card, {List<String> consentIds = const []}) async {
    sentConsentIds.add(consentIds);
    starts.add((registrationId, card));
    return startResult;
  }

  @override
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card, {List<String> consentIds = const []}) async {
    sentConsentIds.add(consentIds);
    duesStarts.add((target, card));
    return startResult;
  }

  @override
  Future<ApiResult<PaymentState>> status(String paymentId) async {
    statusChecks.add(paymentId);
    return statuses.isEmpty ? const Success(PaymentState.pending) : statuses.removeAt(0);
  }
}
