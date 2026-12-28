import '../../../../core/network/api_endpoints.dart';
import '../../../models/services/payment.dart';
import 'services_mappers.dart';

/// `odeme/taksit-secenekleri` (TaksitSecenekleriSonucu), `odeme/baslat` (OdemeBaslatCommand / OdemeBaslatSonucu),
/// `odeme/{id}/durum` (OdemeDurumSonucu) → ödeme modelleri.
abstract final class PaymentMappers {
  /// Başlatma gövdesi. Kart yalnız bu gövdede gider (yanıtta, logda yok); taksit kullanılmaz (tek çekim).
  /// Kartsız gövde yalnız indirimle ücretsize düşen kayıtta gönderilir (sunucu onaylar).
  static Map<String, Object?> startBody(String kayitId, {CardInput? card}) => {
    'kayitId': kayitId,
    'redirectUri': ApiConfig.paymentReturnUrl,
    if (card != null) ..._cardBody(card),
  };

  /// `aidatlarim/odeme` gövdesi. Tutar gönderilmez: sunucu seçilen aylardan hesaplar.
  static Map<String, Object?> duesBody(DuesTarget target, CardInput card) => {
    'sporcuId': target.athleteId,
    'aylar': target.months,
    'redirectUri': ApiConfig.paymentReturnUrl,
    ..._cardBody(card),
  };

  static Map<String, Object?> _cardBody(CardInput card) => {
    'kart': {
      'kartNo': card.number,
      'sonKullanmaAy': card.expiryMonth,
      'sonKullanmaYil': card.expiryYear,
      'cvv': card.cvv,
      'kartSahibi': card.holder,
    },
    'taksitSayisi': 1,
  };

  /// `hizmetBedeli` ödenecek tutardır; `bakiyeDusumu` ondan sunucuda düşülmüştür. Tutar sayı ya da metin gelebilir.
  static PaymentSummary summary(Map<String, dynamic> j) =>
      PaymentSummary(amount: _money(j['hizmetBedeli']), balanceDeduction: _money(j['bakiyeDusumu']) ?? 0);

  static num? _money(Object? v) => switch (v) {
    final num n => n,
    final String s => num.tryParse(s.trim()),
    _ => null,
  };

  /// `yonlendirme` adla gelir; eski / üretilmiş tipte sayı (1–4) olabilir.
  static String? redirection(Object? v) => switch ('${v ?? ''}') {
    '' => null,
    '1' => 'YONLENDIR',
    '2' => 'FORM',
    '3' => 'HTML',
    '4' => 'TAMAMLANDI',
    final s => s,
  };

  /// `OdemeBaslatSonucu` → [PaymentStart]; anlaşılamayan yanıt null (ödeme başlatılamadı sayılır).
  /// Başarısız başlatma sunucuda hata yanıtıdır (404/422); `basarili:false` gelirse çağıran yine reddeder.
  static PaymentStart? start(Map<String, dynamic> j) {
    if (!LiveJson.flag(j, 'basarili', true)) return null;
    if (LiveJson.flag(j, 'odemeGerekmiyor')) return const PaymentStart(kind: PaymentStartKind.free);
    final paymentId = j['odemeId'] as String?;
    if (paymentId == null) return null;
    final redirectUrl = j['redirectUrl'] as String?;
    final attemptNo = j['denemeNo'] as String?;
    final pageKey = j['araSayfaKey'] as String?;
    final kind = redirection(j['yonlendirme']) ?? (redirectUrl != null ? 'YONLENDIR' : null);
    return switch (kind) {
      'YONLENDIR' when redirectUrl != null => PaymentStart(kind: PaymentStartKind.redirect, paymentId: paymentId, redirectUrl: redirectUrl),
      'FORM' || 'HTML' when attemptNo != null && pageKey != null => PaymentStart(
        kind: PaymentStartKind.bankForm,
        paymentId: paymentId,
        attemptNo: attemptNo,
        pageKey: pageKey,
      ),
      'TAMAMLANDI' => PaymentStart(kind: PaymentStartKind.completed, paymentId: paymentId, attemptNo: attemptNo),
      _ => null,
    };
  }

  /// `OdemeDurumSonucu` → [PaymentState]: durum + banka reddi (`yenidenDenenebilir`, `redTuru`, `rezervasyonBitis`).
  static PaymentState state(Map<String, dynamic> j) => PaymentState(
    status(j),
    retryable: LiveJson.flag(j, 'yenidenDenenebilir'),
    rejection: PaymentRejection.parse(j['redTuru']),
    holdUntil: LiveJson.date(j['rezervasyonBitis'])?.toLocal(),
  );

  /// `OdemeDurumu` adla ya da sayıyla.
  static PaymentStatus status(Map<String, dynamic> j) => switch ('${j['durum'] ?? ''}') {
    'BEKLEMEDE' || '1' => PaymentStatus.pending,
    'TAMAMLANDI' || '2' => PaymentStatus.completed,
    'BASARISIZ' || '3' => PaymentStatus.failed,
    'IADE_EDILDI' || 'KISMI_IADE' || '4' || '5' => PaymentStatus.refunded,
    _ => PaymentStatus.unknown,
  };
}
