import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/payment_repository.dart';

/// Elle yönetilen ödeme deposu: yanıtlar alanlardan, durum yoklaması kuyruktan (boşsa `pending`).
class FakePaymentRepository implements PaymentRepository {
  ApiResult<PaymentSummary> summaryResult = const Success(PaymentSummary(amount: 120));
  ApiResult<PaymentStart> startResult = const Success(
    PaymentStart(kind: PaymentStartKind.bankForm, paymentId: 'p1', attemptNo: 'GK1', pageKey: 'anahtar-1'),
  );
  final statuses = <ApiResult<PaymentStatus>>[];

  final summaries = <String>[];
  final starts = <(String, CardInput)>[];
  final statusChecks = <String>[];

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) async {
    summaries.add(registrationId);
    return summaryResult;
  }

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card) async {
    starts.add((registrationId, card));
    return startResult;
  }

  @override
  Future<ApiResult<PaymentStatus>> status(String paymentId) async {
    statusChecks.add(paymentId);
    return statuses.isEmpty ? const Success(PaymentStatus.pending) : statuses.removeAt(0);
  }
}
