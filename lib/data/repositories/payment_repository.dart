import '../../core/network/api_result.dart';
import '../models/services/payment.dart';
import '../services/payment_service.dart';

/// Kartla ödeme (sepet, Başvurularım "Öde", ücretli etkinlik başvurusu, sporcu aidatı).
abstract interface class PaymentRepository {
  /// Ödenecek tutar (sunucudaki hizmet bedeli). Kayıt artık ödeme beklemiyorsa `NotFoundException`.
  Future<ApiResult<PaymentSummary>> summary(String registrationId);

  /// Ödeme için onaylatılacak hukuki metinler; boş liste → onay istenmez (proje kararı 0016).
  Future<ApiResult<List<PaymentConsent>>> consents(PaymentRequest request);

  /// Ödemeyi başlatır; tek çekim (taksit yok). Redden sonra yeniden deneme aynı kayıtla yapılır; durum yanıttaki
  /// (yeni olabilir) `odemeId` ile sorulur. 3D'siz POS reddi 422 `odeme.red_*`; süre dolduysa `kayit.rezervasyon_doldu`.
  /// [consentIds]: onaylanan metinler; eksikse 422 `odeme.onay_eksik`, eski sürümse `onay.gecersiz_metin`.
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card, {List<String> consentIds = const []});

  /// Sporcu aidatı öder. Aidat ödemesi kapalıysa hata kodu `aidat.odeme_kapali`.
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card, {List<String> consentIds = const []});

  /// Durum + banka reddi; reddedildiyse yer [PaymentState.holdUntil]'e kadar tutulur, aynı kayıtla yeniden denenir.
  Future<ApiResult<PaymentState>> status(String paymentId);
}

class PaymentRepositoryImpl implements PaymentRepository {
  PaymentRepositoryImpl(this._service);

  final PaymentService _service;

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) => _service.summary(registrationId);

  @override
  Future<ApiResult<List<PaymentConsent>>> consents(PaymentRequest request) => _service.consents(request);

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card, {List<String> consentIds = const []}) =>
      _service.start(registrationId, card, consentIds: consentIds);

  @override
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card, {List<String> consentIds = const []}) =>
      _service.startDues(target, card, consentIds: consentIds);

  @override
  Future<ApiResult<PaymentState>> status(String paymentId) => _service.status(paymentId);
}
