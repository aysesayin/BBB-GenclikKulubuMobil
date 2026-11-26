import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/application.dart';
import '../application_service.dart';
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

  /// Kayıt bazlı giriş QR'ı (`POST kayitlarim/{id}/qr` → `{basarili, kod, gecerlilik}`); süreli üretilir,
  /// listede taşınmaz. Kod üretilemezse [NotFoundException] (`live.yok`).
  Future<ApiResult<ApplicationTicket>> ticket(String id) async {
    final r = await _live.post(LiveEndpoints.registrationQr(id), parse: (d) => ApplicationMappers.ticket(Json.map(d)));
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(data: final t?) => Success(t),
      Success() => const Failure(NotFoundException(code: 'live.yok')),
    };
  }
}
