import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/application.dart';
import '../../models/services/application_details.dart';
import '../../models/services/cart.dart';
import '../application_service.dart';
import 'live_payment_service.dart';
import 'mappers/application_detail_mappers.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/services_mappers.dart';

/// Başvurularım = canlı `kayitlarim` (KayitDto). Durum süzgeci sunucuda yok → istemcide uygulanır.
class LiveApplicationService extends ApplicationService {
  LiveApplicationService(super.live) : _live = live;

  final DioClient _live;

  @override
  Future<ApiResult<List<Application>>> list({String? status}) => _live.get(
    LiveEndpoints.registrations,
    parse: (d) => LiveJson.maps(
      d is Map ? d['kayitlar'] : d,
    ).map(ApplicationMappers.application).where((a) => ApplicationMappers.matchesFilter(a, status)).toList(),
    cacheKey: 'live.kayitlarim',
  );

  /// `POST kayitlarim/{id}/iptal` 204 döner; iade/kupon tutarı ayrı uçtadır (`iade/hesapla/{id}`).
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

  @override
  Future<ApiResult<RefundQuote>> refundQuote(String id) async {
    final r = await _live.get(LiveEndpoints.refundCalc(id), parse: Json.map);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) => switch (ApplicationDetailMappers.quote(data)) {
        final q? => Success(q),
        null => Failure(_rejected(data)),
      },
    };
  }

  /// Tutar sunucuda hesaplanır; açık talep varsa ya da iade sıfırsa 422.
  @override
  Future<ApiResult<RefundResult>> requestRefund(String id, {String? note}) async {
    final r = await _live.post(
      LiveEndpoints.refundRequest,
      body: {'kayitId': id, if (note != null && note.trim().isNotEmpty) 'aciklama': note.trim()},
      parse: Json.map,
    );
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) => switch (ApplicationDetailMappers.refundResult(data)) {
        final x? => Success(x),
        null => Failure(_rejected(data)),
      },
    };
  }

  static AppException _rejected(Map<String, dynamic> j) {
    final f = ApplicationDetailMappers.failure(j);
    return ValidationException(serverMessage: f.message.isEmpty ? null : f.message, code: f.code.isEmpty ? null : f.code);
  }
}
