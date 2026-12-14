import '../../core/network/api_result.dart';
import '../models/services/application.dart';
import '../models/services/application_details.dart';
import '../models/services/cart.dart';
import '../models/services/program_extras.dart';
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

  /// Ödemeli kaydın iptal talebi (isteğe bağlı açıklama ve belge) ve geri çekilmesi.
  Future<ApiResult<CancelRequest>> requestCancel(String id, {String? note, ({String path, String name})? document, String? childId});
  Future<ApiResult<CancelRequest>> withdrawCancelRequest(String id);

  /// Başvurunun istenen belgeleri; geri çevrileni yeniden yükleme.
  Future<ApiResult<List<RegistrationDocument>>> documents(String id);
  Future<ApiResult<void>> reuploadDocument(String id, String documentId, {required String path, required String name, String? childId});

  /// İptalin sonuçları (son onaydan önce); null → önizleme yok.
  Future<ApiResult<CancelPreview?>> cancelPreview(String id);
  Future<ApiResult<SubmittedApplication?>> submittedApplication(String id);

  /// Başvuru yanıtlarının tamamı (tam değiştirme).
  Future<ApiResult<void>> updateApplication(String id, Map<String, String> answers);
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
  Future<ApiResult<CancelRequest>> requestCancel(String id, {String? note, ({String path, String name})? document, String? childId}) =>
      _service.requestCancel(id, note: note, document: document, childId: childId);

  @override
  Future<ApiResult<CancelRequest>> withdrawCancelRequest(String id) => _service.withdrawCancelRequest(id);

  @override
  Future<ApiResult<List<RegistrationDocument>>> documents(String id) => _service.documents(id);

  @override
  Future<ApiResult<void>> reuploadDocument(String id, String documentId, {required String path, required String name, String? childId}) =>
      _service.reuploadDocument(id, documentId, path: path, name: name, childId: childId);

  @override
  Future<ApiResult<CancelPreview?>> cancelPreview(String id) => _service.cancelPreview(id);

  @override
  Future<ApiResult<SubmittedApplication?>> submittedApplication(String id) => _service.submittedApplication(id);

  @override
  Future<ApiResult<void>> updateApplication(String id, Map<String, String> answers) => _service.updateApplication(id, answers);
}
