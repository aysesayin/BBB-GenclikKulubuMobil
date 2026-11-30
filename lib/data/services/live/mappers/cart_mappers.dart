import '../../../models/services/application.dart';
import '../../../models/services/benefits.dart';
import '../../../models/services/cart.dart';
import 'services_mappers.dart';

/// `rezervasyon` (SepetDto), `rezervasyon/onayla` (CheckoutSonucu), `odeme/baslat` (OdemeBaslatSonucu),
/// `kayitlarim` (KayitDto), `indirimlerim`, `kuponlarim` → mevcut sepet / başvuru modelleri.
abstract final class CartMappers {
  static const selfType = 'KENDISI';

  static CartItem item(Map<String, dynamic> k) {
    final programId = LiveJson.str(k, 'programId');
    final grupId = k['grupId'] as String?;
    return CartItem(
      id: LiveJson.str(k, 'id'),
      title: LiveJson.str(k, 'programAdi'),
      itemId: programId,
      sessionId: grupId,
      facilityName: LiveJson.str(k, 'tesisAdi'),
      start: LiveJson.dateTime(k['baslangicTarihi'], k['baslangicSaati']),
      participantName: LiveJson.str(k, 'katilimciAdi'),
      forSelf: LiveJson.str(k, 'kimIcinTip') == selfType,
      price: LiveJson.number(k, 'birimFiyat'),
      tile: LiveJson.tile(programId),
      icon: 'wave',
    );
  }

  /// `SepetDto.rezervasyonBitis` (yoksa kalemlerin en erken `rezervasyonBitis`i, o da yoksa [expiresAt]: son
  /// `yer tut` yanıtından servisin hatırladığı değer) ve `sunucuZamani` → [Cart.expiresAt] / [Cart.serverTime].
  static Cart cart(Map<String, dynamic> j, {DateTime? expiresAt, int holdMinutes = 5}) {
    final kalemler = LiveJson.maps(j['kalemler']);
    final items = kalemler.map(item).toList();
    final fromItems = kalemler.map((k) => LiveJson.date(k['rezervasyonBitis'])).nonNulls.fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final expiry = LiveJson.date(j['rezervasyonBitis']) ?? fromItems ?? expiresAt;
    return Cart(items: items, expiresAt: items.isEmpty ? null : expiry, serverTime: LiveJson.date(j['sunucuZamani']), holdMinutes: holdMinutes);
  }

  /// `SepeteEklemeSonucu` → [CartHold]. `rezervasyonBitis` yoksa [now] + [holdMinutes].
  static CartHold hold(Map<String, dynamic> j, {required DateTime now, int holdMinutes = 5}) => CartHold(
    cartItemId: LiveJson.str(j, 'kalemId'),
    expiresAt: LiveJson.date(j['rezervasyonBitis']) ?? now.add(Duration(minutes: holdMinutes)),
    serverTime: now,
  );

  /// `CheckoutSonucu` kalemlerinden ödeme bekleyen ilk kayıt (ödeme/baslat girdisi).
  static Map<String, dynamic>? paymentPendingItem(Map<String, dynamic> checkout) =>
      LiveJson.maps(checkout['kalemler']).where((k) => LiveJson.flag(k, 'odemeBekliyor') && k['kayitId'] != null).firstOrNull;

  /// Hiç tamamlanan/beklemeye düşen yoksa ilk kalemin hata mesajı (ConflictException için).
  static ({String code, String message})? failure(Map<String, dynamic> checkout) {
    if (LiveJson.integer(checkout, 'tamamlananSayisi') + LiveJson.integer(checkout, 'beklemeyeDusenSayisi') > 0) return null;
    final first = LiveJson.maps(checkout['kalemler']).firstOrNull;
    return (code: LiveJson.str(first ?? const {}, 'durum', 'BASARISIZ'), message: LiveJson.str(first ?? const {}, 'mesaj'));
  }

  /// Ödeme gerekmeyen (ücretsiz / bekleme listesi) onay → [CheckoutStatus.paid].
  static CheckoutResult checkoutWithoutPayment(Map<String, dynamic> checkout) {
    final first = LiveJson.maps(checkout['kalemler']).firstOrNull;
    return CheckoutResult(orderId: (first?['kayitId'] as String?) ?? LiveJson.str(checkout, 'sepetId'), status: CheckoutStatus.paid);
  }

  /// `OdemeBaslatSonucu` → [CheckoutResult]. Alan adı kodda `redirectUrl` (belgede `odemeAdresi`); ikisi de okunur.
  static CheckoutResult checkout(Map<String, dynamic> odeme, {required String fallbackOrderId}) {
    final url = (odeme['redirectUrl'] ?? odeme['odemeAdresi']) as String?;
    final ok = LiveJson.flag(odeme, 'basarili', true);
    return CheckoutResult(
      orderId: (odeme['odemeId'] as String?) ?? fallbackOrderId,
      paymentUrl: url,
      status: !ok
          ? CheckoutStatus.failed
          : LiveJson.flag(odeme, 'odemeGerekmiyor')
          ? CheckoutStatus.paid
          : url == null
          ? CheckoutStatus.failed
          : CheckoutStatus.pending3ds,
    );
  }

  /// `IndirimDurumOzeti` → [EligibleDiscount]. Yalnız YUZDE tipi oran taşır; TUTAR tipi oran 0 (sepette kullanılamaz).
  static EligibleDiscount discount(Map<String, dynamic> j) => EligibleDiscount(
    id: LiveJson.str(j, 'hakId'),
    typeId: LiveJson.str(j, 'indirimId'),
    name: LiveJson.str(j, 'ad'),
    rate: LiveJson.str(j, 'tip') == 'YUZDE' ? LiveJson.number(j, 'deger').round() : 0,
    status: switch (LiveJson.str(j, 'durum')) {
      'ONAYLANDI' => DiscountStatus.approved,
      'BEKLIYOR' => DiscountStatus.pending,
      'RED' => DiscountStatus.rejected,
      'SURESI_DOLDU' => DiscountStatus.expired,
      _ => DiscountStatus.unknown,
    },
    validUntil: LiveJson.date(j['bitis']),
  );

  static Coupon coupon(Map<String, dynamic> j) {
    final desc = LiveJson.str(j, 'aciklama');
    return Coupon(
      id: LiveJson.str(j, 'id'),
      title: desc.isNotEmpty ? desc : LiveJson.str(j, 'kod'),
      kind: LiveJson.str(j, 'tip') == 'YUZDE' ? 'percent' : 'amount',
      value: LiveJson.number(j, 'deger'),
      used: !LiveJson.flag(j, 'kullanilabilirMi', true),
    );
  }

  /// `bakiyem` + `kuponlarim` → [CouponWallet] (bakiye = cüzdan; kuponlar liste).
  static CouponWallet wallet({Map<String, dynamic>? bakiye, List<Map<String, dynamic>> kuponlar = const []}) =>
      CouponWallet(balance: LiveJson.number(bakiye ?? const {}, 'bakiye'), items: kuponlar.map(coupon).toList());
}

/// `KayitDto` → [Application]; `kayitlarim/{id}/iptal` (204) → [CancelResult]; `kayitlarim/{id}/qr` → [ApplicationTicket].
abstract final class ApplicationMappers {
  static ApplicationStatus status(String durum, String odeme) => switch (durum) {
    'BEKLEMEDE' => odeme == 'BEKLEMEDE' || odeme == 'YOK' ? ApplicationStatus.pendingPayment : ApplicationStatus.approved,
    'ONAYLANDI' => ApplicationStatus.approved,
    'BEKLEME_LISTESI' => ApplicationStatus.waitlist,
    'IPTAL' || 'VATANDAS_IPTAL' || 'BIRAKTI' => ApplicationStatus.cancelled,
    'TAMAMLANDI' => ApplicationStatus.attended,
    _ => ApplicationStatus.unknown,
  };

  static Application application(Map<String, dynamic> j) {
    final st = status(LiveJson.str(j, 'durum'), LiveJson.str(j, 'odemeDurumu'));
    final programId = LiveJson.str(j, 'programId');
    final start = LiveJson.date(j['baslangicTarihi']), end = LiveJson.date(j['bitisTarihi']);
    final time = LiveJson.str(j, 'baslangicSaati');
    final who = LiveJson.str(j, 'katilimciTipi') == CartMappers.selfType ? '' : (j['cocukId'] == null ? '' : 'Çocuk');
    final grup = LiveJson.str(j, 'grupAdi');
    final queue = (j['beklemeSirasi'] as num?)?.toInt();
    final active = switch (st) {
      ApplicationStatus.approved || ApplicationStatus.pendingPayment || ApplicationStatus.waitlist => true,
      _ => false,
    };
    return Application(
      id: LiveJson.str(j, 'id'),
      title: LiveJson.str(j, 'programAdi'),
      subtitle: [
        LiveJson.str(j, 'tesisAdi'),
        if (start != null) end == null || end == start ? _dmy(start) : '${_dmy(start)}–${_dmy(end)}',
        if (time.length >= 5) time.substring(0, 5),
        if (grup.isNotEmpty) grup,
        if (who.isNotEmpty) who,
      ].where((s) => s.isNotEmpty).join(' · '),
      status: st,
      paid: LiveJson.str(j, 'odemeDurumu') == 'ODENDI',
      paymentDueAt: st == ApplicationStatus.pendingPayment ? LiveJson.date(j['rezervasyonBitis']) : null,
      note: queue == null ? null : 'Bekleme sırası: $queue',
      canCancel: active,
      cancelKind: switch (st) {
        ApplicationStatus.waitlist => CancelKind.withdraw,
        ApplicationStatus.pendingPayment => CancelKind.cancel,
        _ => CancelKind.request,
      },
      sourceType: ApplicationSource.service,
      sourceId: programId,
      tile: LiveJson.tile(programId),
      icon: 'wave',
    );
  }

  static bool matchesFilter(Application a, String? status) => switch (status) {
    'active' => a.isActive,
    'past' => !a.isActive,
    _ => true,
  };

  static ApplicationTicket? ticket(Map<String, dynamic> j) {
    final code = j['kod'] as String?;
    if (!LiveJson.flag(j, 'basarili', true) || code == null || code.isEmpty) return null;
    return ApplicationTicket(qrToken: code, code: code.length > 4 ? code.substring(code.length - 4) : code);
  }

  static String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
}
