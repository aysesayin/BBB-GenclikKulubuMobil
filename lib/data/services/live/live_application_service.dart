import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/application.dart';
import '../../models/services/application_details.dart';
import '../../models/services/cart.dart';
import '../../models/services/program_extras.dart';
import '../application_service.dart';
import 'live_document_uploader.dart';
import 'live_payment_service.dart';
import 'mappers/application_detail_mappers.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/registration_mappers.dart';
import 'mappers/services_mappers.dart';

/// Başvurularım = canlı `kayitlarim` (KayitDto). Durum süzgeci sunucuda yok → istemcide uygulanır.
class LiveApplicationService extends ApplicationService {
  LiveApplicationService(super.live, {LiveDocumentUploader? uploader}) : _live = live, _uploader = uploader ?? LiveDocumentUploader(live);

  final DioClient _live;

  /// İptal talebi (`IPTAL_TALEBI`) ve geri çevrilen kayıt belgesi (`KAYIT`) yüklemesi.
  final LiveDocumentUploader _uploader;

  /// Belge varlık tipleri (`BelgeVarlikTipi`).
  static const cancelRequestDocument = 'IPTAL_TALEBI';
  static const registrationDocument = 'KAYIT';

  @override
  Future<ApiResult<List<Application>>> list({String? status}) => _live.get(
    LiveEndpoints.registrations,
    parse: (d) => LiveJson.maps(
      d is Map ? d['kayitlar'] : d,
    ).map(ApplicationMappers.application).where((a) => ApplicationMappers.matchesFilter(a, status)).toList(),
    cacheKey: 'live.kayitlarim',
  );

  /// `POST kayitlarim/{id}/iptal` 204 döner. Ödemeli kayıtta 409 `kayit.iptal_onay_gerekir`: iptal talebi gönderilir
  /// ([requestCancel]).
  @override
  Future<ApiResult<CancelResult>> cancel(String id) async {
    final r = await _live.post(LiveEndpoints.registrationCancel(id), body: const <String, dynamic>{}, parse: Json.ignore);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success() => const Success(CancelResult(status: ApplicationStatus.cancelled)),
    };
  }

  /// Ödeme bekleyen kayıt ("Öde"): kart adımına hazırlık ([prepareLivePayment]; web Başvurularım ile aynı).
  @override
  Future<ApiResult<CheckoutResult>> pay(String id) => prepareLivePayment(_live, id);

  /// Kayıt bazlı giriş QR'ı (`POST kayitlarim/{id}/qr` → `{basarili, kod, gecerlilik}`); süreli üretilir, listede
  /// taşınmaz. Üretilemezse (`basarili: false`, ör. ödeme kesinleşmedi) sunucu gerekçesiyle [ConflictException];
  /// `GET bekleme-teklifleri` → yalnız yanıt bekleyen ve süresi geçmemiş teklifler (`BeklemeTeklifiDto`).
  @override
  Future<ApiResult<List<WaitlistOffer>>> offers() =>
      _live.get(LiveEndpoints.waitlistOffers, parse: (d) => Json.list(d, ApplicationMappers.offer));

  /// `POST bekleme-teklifleri/{id}/kabul|red` (204). Kabul kaydı onaylar (sunucu ödeme adımı açmaz); süresi geçmiş
  /// ya da yanıtlanmış teklif 422 `teklif.yanitlanamaz`.
  @override
  Future<ApiResult<void>> respondOffer(String id, {required bool accept}) => _live.post(
    accept ? LiveEndpoints.waitlistAccept(id) : LiveEndpoints.waitlistReject(id),
    body: const <String, dynamic>{},
    parse: Json.ignore,
  );

  /// QR yoklaması kullanılmayan programda sunucu 422 döner.
  @override
  Future<ApiResult<ApplicationTicket>> ticket(String id) async {
    final r = await _live.post(LiveEndpoints.registrationQr(id), parse: Json.map);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) => switch (ApplicationMappers.ticket(data)) {
        final t? => Success(t),
        null => Failure(_ticketFailure(data)),
      },
    };
  }

  static AppException _ticketFailure(Map<String, dynamic> j) {
    final f = ApplicationMappers.ticketFailure(j);
    return ConflictException(serverMessage: f.message.isEmpty ? null : f.message, code: f.code);
  }

  @override
  Future<ApiResult<List<AttendanceRecord>>> attendance(String id) =>
      _live.get(LiveEndpoints.registrationAttendance(id), parse: (d) => Json.list(d, ApplicationDetailMappers.attendance));

  @override
  Future<ApiResult<List<AcceptedConsent>>> consents(String id) =>
      _live.get(LiveEndpoints.registrationConsents(id), parse: (d) => Json.list(d, ApplicationDetailMappers.consent));

  @override
  Future<ApiResult<List<RemainingQuota>>> remainingQuota(String programId, {String? childId}) => _live.get(
    LiveEndpoints.remainingQuota(programId),
    query: childId == null ? null : {'cocukId': childId},
    parse: (d) => Json.list(d, ApplicationDetailMappers.quota),
  );

  @override
  Future<ApiResult<List<MakeUpRequest>>> makeUpRequests() =>
      _live.get(LiveEndpoints.makeupRequests, parse: (d) => Json.list(d, ApplicationDetailMappers.makeUp));

  /// `POST telafi/talep`: kapalı, süre geçmiş, belge eksik, sınır dolu → 422 ya da `basarili: false`.
  @override
  Future<ApiResult<void>> requestMakeUp(String id, {required String lessonId, required MakeUpReason reason, String? note}) async {
    final r = await _live.post(
      LiveEndpoints.makeupRequest,
      body: {
        'kayitId': id,
        'kacirilanDersId': lessonId,
        'gerekceTipi': reason == MakeUpReason.report ? 'RAPOR' : 'MAZERET',
        if (note != null && note.trim().isNotEmpty) 'aciklama': note.trim(),
      },
      parse: Json.map,
    );
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) => data['basarili'] == false ? Failure(_rejected(data)) : const Success(null),
    };
  }

  @override
  Future<ApiResult<void>> cancelMakeUp(String requestId) =>
      _live.post(LiveEndpoints.makeupCancel(requestId), body: const <String, dynamic>{}, parse: Json.ignore);

  @override
  Future<ApiResult<List<RefundRequest>>> refundRequests() =>
      _live.get(LiveEndpoints.refundRequests, parse: (d) => Json.list(d, ApplicationDetailMappers.refund));

  /// `POST kayitlarim/{id}/iptal-talebi {aciklama?, belgeId?}` → 201 `IptalTalebiOzetDto`. Belge önce `IPTAL_TALEBI`
  /// olarak yüklenir (site ile aynı; çocuk kaydında belgenin sahibi çocuk). 409 bekleyen talep var
  /// (`kayit.iptal_talebi_mevcut`), 422 talep gereksiz / belge geçersiz / kayıt uygun değil.
  @override
  Future<ApiResult<CancelRequest>> requestCancel(
    String id, {
    String? note,
    ({String path, String name})? document,
    String? childId,
  }) async {
    String? documentId;
    if (document != null) {
      final up = await _uploader.upload(path: document.path, fileName: document.name, entityType: cancelRequestDocument, childId: childId);
      switch (up) {
        case Failure(:final error):
          return Failure(error);
        case Success(:final data):
          documentId = data;
      }
    }
    final text = note?.trim() ?? '';
    return _live.post(
      LiveEndpoints.registrationCancelRequest(id),
      body: {if (text.isNotEmpty) 'aciklama': text, 'belgeId': ?documentId},
      parse: (d) => ApplicationMappers.cancelRequest(Json.map(d)),
    );
  }

  /// `POST kayitlarim/{id}/iptal-talebi/geri-cek` → `IptalTalebiOzetDto`; bekleyen talep yoksa 404.
  @override
  Future<ApiResult<CancelRequest>> withdrawCancelRequest(String id) => _live.post(
    LiveEndpoints.registrationCancelRequestWithdraw(id),
    body: const <String, dynamic>{},
    parse: (d) => ApplicationMappers.cancelRequest(Json.map(d)),
  );

  /// `GET kayitlarim/{id}/belgeler`: başkasının kaydında boş liste.
  @override
  Future<ApiResult<List<RegistrationDocument>>> documents(String id) =>
      _live.get(LiveEndpoints.registrationDocuments(id), parse: (d) => Json.list(d, ApplicationDetailMappers.document));

  /// Dosya `KAYIT` olarak yüklenir, sonra `PUT kayitlarim/{id}/belgeler/{belgeId} {belgeId}`; yalnız geri çevrilen belge.
  /// 409 süre doldu / başvuru kapandı / karar değişti, 422 belge kullanılamıyor.
  @override
  Future<ApiResult<void>> reuploadDocument(String id, String documentId, {required String path, required String name, String? childId}) async {
    final up = await _uploader.upload(path: path, fileName: name, entityType: registrationDocument, childId: childId);
    return switch (up) {
      Failure(:final error) => Failure(error),
      Success(:final data) => _live.put(LiveEndpoints.registrationDocument(id, documentId), body: {'belgeId': data}, parse: Json.ignore),
    };
  }

  static AppException _rejected(Map<String, dynamic> j) {
    final f = ApplicationDetailMappers.failure(j);
    return ValidationException(serverMessage: f.message.isEmpty ? null : f.message, code: f.code.isEmpty ? null : f.code);
  }

  /// İptalden önce sonuçları gösterir: geri yüklenecek kupon/bakiye, birlikte kapanacak veli kaydı; ödemeli kayıtta
  /// iptal talebi kipi (`onayGerekir`, iade yolu, süre geçti). Uç yoksa (eski sunucu, 404) null → sade onay.
  @override
  Future<ApiResult<CancelPreview?>> cancelPreview(String id) async {
    final r = await _live.get(LiveEndpoints.registrationCancelPreview(id), parse: (d) => RegistrationMappers.cancelPreview(Json.map(d)));
    return switch (r) {
      Failure(error: NotFoundException(code: null)) => const Success(null),
      Failure(:final error) => Failure(error),
      Success(:final data) => Success(data),
    };
  }

  @override
  Future<ApiResult<SubmittedApplication?>> submittedApplication(String id) => _live.get(
    LiveEndpoints.registrationApplication(id),
    parse: (d) => RegistrationMappers.submitted(Json.map(d)),
  );

  /// 204; sonuçlanmış kayıt ya da başlamış programda 422 (`kayit.basvuru_duzeltilemez` / `kayit.basvuru_suresi_gecti`).
  @override
  Future<ApiResult<void>> updateApplication(String id, Map<String, String> answers) =>
      _live.put(LiveEndpoints.registrationApplication(id), body: {'yanitlar': answers}, parse: Json.ignore);
}
