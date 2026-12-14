import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/services/application.dart';
import '../models/services/application_details.dart';
import '../models/services/cart.dart';
import '../models/services/program_extras.dart';

/// Başvurularım: liste (durum filtresi), iptal, ödeme bekleyen kaydın ödemesi ve giriş QR'ı.
class ApplicationService {
  ApplicationService(this._client);

  final DioClient _client;

  /// [status]: `active` | `past` | null (tümü).
  Future<ApiResult<List<Application>>> list({String? status}) => _client.get(
        ApiEndpoints.applications,
        query: status == null ? null : {'status': status},
        parse: (d) => Json.list(d, Application.fromJson),
        cacheKey: 'svc.applications',
      );

  Future<ApiResult<CancelResult>> cancel(String id) =>
      _client.post(ApiEndpoints.cancelApplication(id), parse: (d) => CancelResult.fromJson(Json.map(d)));

  /// Ödeme bekleyen kaydın ödemesini başlatır: 3D Secure adresi ya da (indirimle tutar sıfırsa) ödeme gerekmedi.
  Future<ApiResult<CheckoutResult>> pay(String id) =>
      _client.post(ApiEndpoints.payApplication(id), parse: (d) => CheckoutResult.fromJson(Json.map(d)));

  /// Bekleme listesi yer teklifleri. Mock sözleşmesinde yok → boş liste.
  Future<ApiResult<List<WaitlistOffer>>> offers() async => const Success([]);

  /// Teklife yanıt: [accept] → kabul (kayıt onaylanır), değilse ret (yer sıradakine geçer).
  Future<ApiResult<void>> respondOffer(String id, {required bool accept}) async => const Failure(NotFoundException());

  /// Kaydın giriş QR'ı ([Application.ticketOnDemand] kayıtlar için; diğerlerinde bilet listede gelir).
  Future<ApiResult<ApplicationTicket>> ticket(String id) =>
      _client.post(ApiEndpoints.applicationTicket(id), parse: (d) => ApplicationTicket.fromJson(Json.map(d)));

  // Başvuru ayrıntısı: mock sözleşmesinde yok → boş; talepler kapalı.
  Future<ApiResult<List<AttendanceRecord>>> attendance(String id) async => const Success([]);
  Future<ApiResult<List<AcceptedConsent>>> consents(String id) async => const Success([]);
  Future<ApiResult<List<RemainingQuota>>> remainingQuota(String programId, {String? childId}) async => const Success([]);
  Future<ApiResult<List<MakeUpRequest>>> makeUpRequests() async => const Success([]);
  Future<ApiResult<void>> requestMakeUp(String id, {required String lessonId, required MakeUpReason reason, String? note}) async =>
      const Failure(NotFoundException());
  Future<ApiResult<void>> cancelMakeUp(String requestId) async => const Failure(NotFoundException());
  Future<ApiResult<List<RefundRequest>>> refundRequests() async => const Success([]);

  /// Ödemeli kaydın iptal talebi (proje kararı 0014; ayrı iade talebi yok). [document]: isteğe bağlı belge
  /// (`path`, `name`), talepten önce yüklenir. [childId]: kayıt çocuk adınaysa belgenin sahibi.
  Future<ApiResult<CancelRequest>> requestCancel(String id, {String? note, ({String path, String name})? document, String? childId}) async =>
      const Failure(NotFoundException());

  /// Bekleyen iptal talebini geri çeker; kayıt değişmez.
  Future<ApiResult<CancelRequest>> withdrawCancelRequest(String id) async => const Failure(NotFoundException());

  /// Başvurunun istenen belgeleri ve kararları (proje kararı 0013).
  Future<ApiResult<List<RegistrationDocument>>> documents(String id) async => const Success([]);

  /// Geri çevrilen belgeyi yeni dosyayla değiştirir (dosya önce `varlikTipi=KAYIT` ile yüklenir).
  Future<ApiResult<void>> reuploadDocument(String id, String documentId, {required String path, required String name, String? childId}) async =>
      const Failure(NotFoundException());

  /// İptalin sonuçları (`kayitlarim/{id}/iptal-onizleme`); null → önizleme yok, sade onay.
  Future<ApiResult<CancelPreview?>> cancelPreview(String id) async => const Success(null);

  /// Gönderilen başvuru yanıtları (`GET kayitlarim/{id}/basvuru`); null → gösterilmez.
  Future<ApiResult<SubmittedApplication?>> submittedApplication(String id) async => const Success(null);

  /// Yanıtları düzeltir (`PUT kayitlarim/{id}/basvuru`, tam değiştirme: gönderilmeyen isteğe bağlı alan silinir).
  Future<ApiResult<void>> updateApplication(String id, Map<String, String> answers) async => const Failure(NotFoundException());
}
