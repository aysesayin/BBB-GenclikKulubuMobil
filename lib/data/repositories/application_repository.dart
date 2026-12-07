import '../../core/network/api_result.dart';
import '../models/services/application.dart';
import '../models/services/application_details.dart';
import '../models/services/cart.dart';
import '../services/application_service.dart';

/// Başvurularım (havuz, kurs, etkinlik başvuruları).
abstract interface class ApplicationRepository {
  Future<ApiResult<List<Application>>> list({String? status});
  Future<ApiResult<CancelResult>> cancel(String id);

  /// Ödeme bekleyen kaydın ödemesini başlatır.
  Future<ApiResult<CheckoutResult>> pay(String id);

  /// Kaydın (süreli) giriş QR'ı.
  Future<ApiResult<ApplicationTicket>> ticket(String id);

  /// Bekleme listesi yer teklifleri (yanıt bekleyenler).
  Future<ApiResult<List<WaitlistOffer>>> offers();

  /// Teklife yanıt: kabul ya da ret.
  Future<ApiResult<void>> respondOffer(String id, {required bool accept});

  Future<ApiResult<List<AttendanceRecord>>> attendance(String id);
  Future<ApiResult<List<AcceptedConsent>>> consents(String id);
  Future<ApiResult<List<RemainingQuota>>> remainingQuota(String programId, {String? childId});
  Future<ApiResult<List<MakeUpRequest>>> makeUpRequests();
  Future<ApiResult<void>> requestMakeUp(String id, {required String lessonId, required MakeUpReason reason, String? note});
  Future<ApiResult<void>> cancelMakeUp(String requestId);
  Future<ApiResult<List<RefundRequest>>> refundRequests();
  Future<ApiResult<RefundQuote>> refundQuote(String id);
  Future<ApiResult<RefundResult>> requestRefund(String id, {String? note});
}

class ApplicationRepositoryImpl implements ApplicationRepository {
  ApplicationRepositoryImpl(this._service);

  final ApplicationService _service;

  @override
  Future<ApiResult<List<Application>>> list({String? status}) => _service.list(status: status);

  @override
  Future<ApiResult<CancelResult>> cancel(String id) => _service.cancel(id);

  @override
  Future<ApiResult<CheckoutResult>> pay(String id) => _service.pay(id);

  @override
  Future<ApiResult<ApplicationTicket>> ticket(String id) => _service.ticket(id);

  @override
  Future<ApiResult<List<WaitlistOffer>>> offers() => _service.offers();

  @override
  Future<ApiResult<void>> respondOffer(String id, {required bool accept}) => _service.respondOffer(id, accept: accept);

  @override
  Future<ApiResult<List<AttendanceRecord>>> attendance(String id) => _service.attendance(id);

  @override
  Future<ApiResult<List<AcceptedConsent>>> consents(String id) => _service.consents(id);

  @override
  Future<ApiResult<List<RemainingQuota>>> remainingQuota(String programId, {String? childId}) =>
      _service.remainingQuota(programId, childId: childId);

  @override
  Future<ApiResult<List<MakeUpRequest>>> makeUpRequests() => _service.makeUpRequests();

  @override
  Future<ApiResult<void>> requestMakeUp(String id, {required String lessonId, required MakeUpReason reason, String? note}) =>
      _service.requestMakeUp(id, lessonId: lessonId, reason: reason, note: note);

  @override
  Future<ApiResult<void>> cancelMakeUp(String requestId) => _service.cancelMakeUp(requestId);

  @override
  Future<ApiResult<List<RefundRequest>>> refundRequests() => _service.refundRequests();

  @override
  Future<ApiResult<RefundQuote>> refundQuote(String id) => _service.refundQuote(id);

  @override
  Future<ApiResult<RefundResult>> requestRefund(String id, {String? note}) => _service.requestRefund(id, note: note);
}
