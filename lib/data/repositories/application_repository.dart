import '../../core/network/api_result.dart';
import '../models/services/application.dart';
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
}
