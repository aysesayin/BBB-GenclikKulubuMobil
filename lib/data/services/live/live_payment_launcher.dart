import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/cart.dart';
import '../cart_payment_launcher.dart';
import 'mappers/cart_mappers.dart';

/// Başlatılan canlı ödemenin kimliği: `LiveCartService.checkout` yazar, [LivePaymentLauncher] okur.
/// (`PaymentLauncher.open` yalnız adres alır; `odeme/{id}/durum` için kimlik buradan gelir.)
class LivePaymentTracker {
  String? pendingPaymentId;
}

/// Ödeme bekleyen kaydın ödemesini başlatır: `POST odeme/baslat {kayitId, redirectUri}` → [CheckoutResult].
/// İndirimler sunucuda uygulanır; tutar sıfıra inerse `odemeGerekmiyor` → [CheckoutStatus.paid]. 3D Secure gerekiyorsa
/// ödeme kimliği [tracker]a yazılır ([LivePaymentLauncher] dönüşte `odeme/{id}/durum` yoklar).
/// Sepet onayı, Başvurularım'daki "Öde" ve ücretli etkinlik başvurusu aynı adımı kullanır.
Future<ApiResult<CheckoutResult>> startLivePayment(DioClient live, LivePaymentTracker tracker, String kayitId) async {
  final r = await live.post(
    LiveEndpoints.paymentStart,
    body: {'kayitId': kayitId, 'redirectUri': ApiConfig.paymentReturnUrl},
    parse: (d) => CartMappers.checkout(Json.map(d), fallbackOrderId: kayitId),
  );
  if (r case Success(:final data) when data.status == CheckoutStatus.pending3ds) tracker.pendingPaymentId = data.orderId;
  return r;
}

typedef UrlOpener = Future<bool> Function(Uri uri);

/// Canlı 3D Secure: POS adresi **dış tarayıcıda** açılır (kart verisi uygulamadan geçmez),
/// ardından `GET odeme/{id}/durum` [interval] aralıkla [timeout] süresince yoklanır.
/// TAMAMLANDI → success, BASARISIZ → failed, süre dolarsa pending (VM sepeti yeniden yükler).
class LivePaymentLauncher implements PaymentLauncher {
  LivePaymentLauncher(
    this._live, {
    required LivePaymentTracker tracker,
    UrlOpener? opener,
    this.interval = const Duration(seconds: 3),
    this.timeout = const Duration(minutes: 5),
  }) : _tracker = tracker,
       _open = opener ?? _launchExternal;

  final DioClient _live;
  final LivePaymentTracker _tracker;
  final UrlOpener _open;
  final Duration interval;
  final Duration timeout;

  static Future<bool> _launchExternal(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

  @override
  Future<PaymentOutcome> open(String paymentUrl) async {
    final uri = Uri.tryParse(paymentUrl);
    if (uri == null || !uri.hasScheme) return PaymentOutcome.failed;
    final paymentId = _tracker.pendingPaymentId;
    if (!await _open(uri)) return PaymentOutcome.failed;
    if (paymentId == null) return PaymentOutcome.pending;

    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(interval);
      final r = await _live.get(LiveEndpoints.paymentStatus(paymentId), parse: Json.map);
      final durum = r.dataOrNull?['durum'] as String?;
      if (durum == 'TAMAMLANDI') {
        _tracker.pendingPaymentId = null;
        return PaymentOutcome.success;
      }
      if (durum == 'BASARISIZ') {
        _tracker.pendingPaymentId = null;
        return PaymentOutcome.failed;
      }
    }
    return PaymentOutcome.pending;
  }
}
