import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/cart.dart';
import '../../models/services/payment.dart';
import '../payment_service.dart';
import 'mappers/payment_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı ödeme (`odeme/*`, site kart formuyla aynı sözleşme). Kart verisi yalnız [start] gövdesinde gider.
class LivePaymentService implements PaymentService {
  LivePaymentService(this._live);

  final DioClient _live;

  /// Sunucu bankayı 30 sn'ye kadar bekler. Uygulama daha önce vazgeçerse kart formu yeniden açılır ve kişi, bankada
  /// süren çekimin üstüne ikinci kez öder.
  static const startTimeout = Duration(seconds: 45);

  @override
  Future<ApiResult<PaymentSummary>> summary(String registrationId) => livePaymentSummary(_live, registrationId);

  @override
  Future<ApiResult<PaymentSummary>> duesInfo() => _live.get(LiveEndpoints.duesPayInfo, parse: (d) => PaymentMappers.summary(Json.map(d)));

  /// `GET onay-metinleri/odeme?programId=` (aidatta `?aidat=true`). Metinler programın kurumuna göredir: program
  /// bilinmiyorsa önce `kayitlarim`'dan bulunur, bulunamazsa sorulmaz (genel setin metni yanlışlıkla onaylatılmasın).
  @override
  Future<ApiResult<List<PaymentConsent>>> consents(PaymentRequest request) async {
    final Map<String, dynamic> query;
    if (request.dues != null) {
      query = {'aidat': true};
    } else {
      final known = request.programId ?? '';
      final program = known.isNotEmpty ? Success(known) : await _programOf(request.registrationId);
      switch (program) {
        case Failure(:final error):
          return Failure(error);
        case Success(:final data):
          query = {'programId': data};
      }
    }
    return _live.get(LiveEndpoints.paymentConsents, query: query, parse: PaymentMappers.consents);
  }

  Future<ApiResult<String>> _programOf(String registrationId) async {
    final r = await _live.get(LiveEndpoints.registrations, parse: (d) => LiveJson.maps(d is Map ? d['kayitlar'] : d));
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) => switch (data.where((j) => LiveJson.str(j, 'id') == registrationId).map((j) => LiveJson.str(j, 'programId')).firstOrNull) {
        final id? when id.isNotEmpty => Success(id),
        _ => const Failure(NotFoundException()),
      },
    };
  }

  @override
  Future<ApiResult<PaymentStart>> start(String registrationId, CardInput card, {PaymentApprovals approvals = const PaymentApprovals()}) =>
      _start(LiveEndpoints.paymentStart, PaymentMappers.startBody(registrationId, card: card, approvals: approvals));

  /// Yanıt kayıt ödemesiyle aynı; banka sayfası ve durum yoklaması ortak.
  @override
  Future<ApiResult<PaymentStart>> startDues(DuesTarget target, CardInput card, {PaymentApprovals approvals = const PaymentApprovals()}) =>
      _start(LiveEndpoints.duesPay, PaymentMappers.duesBody(target, card, approvals: approvals));

  Future<ApiResult<PaymentStart>> _start(String path, Map<String, Object?> body) async {
    final r = await _live.post(path, body: body, parse: Json.map, receiveTimeout: startTimeout);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) => switch (PaymentMappers.start(data)) {
        final start? => Success(start),
        null => Failure(ValidationException(serverMessage: _message(data), code: data['hataKodu'] as String?)),
      },
    };
  }

  @override
  Future<ApiResult<PaymentState>> status(String paymentId) =>
      _live.get(LiveEndpoints.paymentStatus(paymentId), parse: (d) => PaymentMappers.state(Json.map(d)));
}

Future<ApiResult<PaymentSummary>> livePaymentSummary(DioClient live, String kayitId) => live.get(
  LiveEndpoints.paymentSummary,
  query: {'kayitId': kayitId},
  parse: (d) => PaymentMappers.summary(Json.map(d)),
);

/// Ödeme bekleyen kaydı kart adımına hazırlar (sitenin `odemeyeGec`'i): hizmet bedeli sorulur; indirimler tutarı
/// sıfırladıysa kartsız başlatılır ve kayıt onaylanır ([CheckoutStatus.paid]); değilse kart gerekir
/// ([CheckoutStatus.pending3ds], tutar [CheckoutResult.amount]'ta, bakiyeden karşılanan [CheckoutResult.balanceDeduction]'da).
Future<ApiResult<CheckoutResult>> prepareLivePayment(DioClient live, String kayitId) async {
  final summary = await livePaymentSummary(live, kayitId);
  if (summary case Failure(:final error)) return Failure(error);
  final amount = summary.dataOrNull?.amount;
  final balance = summary.dataOrNull?.balanceDeduction ?? 0;
  if (amount == null || amount > 0) {
    return Success(CheckoutResult(orderId: kayitId, status: CheckoutStatus.pending3ds, amount: amount, balanceDeduction: balance));
  }
  final r = await live.post(LiveEndpoints.paymentStart, body: PaymentMappers.startBody(kayitId), parse: Json.map);
  return r.map(
    (j) => LiveJson.flag(j, 'odemeGerekmiyor') || LiveJson.flag(j, 'kayitOnaylandi')
        ? CheckoutResult(orderId: kayitId, status: CheckoutStatus.paid)
        : CheckoutResult(orderId: kayitId, status: CheckoutStatus.failed, message: _message(j)),
  );
}

String? _message(Map<String, dynamic> j) {
  final m = LiveJson.str(j, 'mesaj').trim();
  return m.isEmpty ? null : m;
}
