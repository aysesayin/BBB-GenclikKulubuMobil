import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/application.dart';
import '../../models/services/cart.dart';
import '../application_service.dart';
import 'live_payment_launcher.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/services_mappers.dart';

/// Başvurularım = canlı `kayitlarim` (KayitDto). Durum süzgeci sunucuda yok → istemcide uygulanır.
class LiveApplicationService extends ApplicationService {
  /// [tracker] ödeme başlatıcıyla ([LivePaymentLauncher]) paylaşılır: dönüşte ödeme durumu bu kimlikle yoklanır.
  LiveApplicationService(super.live, {required LivePaymentTracker tracker}) : _live = live, _tracker = tracker;

  final DioClient _live;
  final LivePaymentTracker _tracker;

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

  /// Ödeme bekleyen kayıt ("Öde"): `POST odeme/baslat` (web Başvurularım ile aynı).
  @override
  Future<ApiResult<CheckoutResult>> pay(String id) => startLivePayment(_live, _tracker, id);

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
}
