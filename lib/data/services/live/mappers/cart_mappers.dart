import '../../../models/services/application.dart';
import '../../../models/services/benefits.dart';
import '../../../models/services/cart.dart';
import '../../../models/services/program_application.dart';
import '../../../models/services/program_conditions.dart';
import '../../../models/services/session.dart';
import 'services_mappers.dart';

/// `rezervasyon` (SepetDto), `rezervasyon/onayla` (CheckoutSonucu),
/// `kayitlarim` (KayitDto), `indirimlerim`, `kuponlarim` → mevcut sepet / başvuru modelleri.
abstract final class CartMappers {
  static const selfType = 'KENDISI';

  /// Kontenjan dolu, yer tutulamamış kalem (`SepetKalemDurumu`).
  static const quotaFull = 'KONTENJAN_DOLDU';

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
      waitlist: LiveJson.str(k, 'kalemDurumu') == quotaFull,
      escort: LiveJson.flag(k, 'veliKalemi')
          ? Escort.parent
          : k['eslikGrubuId'] != null
          ? Escort.child
          : Escort.none,
    );
  }

  /// `SepetDto.rezervasyonBitis` (yoksa kalemlerin en erken `rezervasyonBitis`i, o da yoksa [expiresAt]: son
  /// `yer tut` yanıtından servisin hatırladığı değer) ve `sunucuZamani` → [Cart.expiresAt] / [Cart.serverTime].
  static Cart cart(Map<String, dynamic> j, {DateTime? expiresAt, int holdMinutes = 5}) {
    final kalemler = LiveJson.maps(j['kalemler']);
    final items = kalemler.map(item).toList();
    final fromItems = kalemler.map((k) => LiveJson.date(k['rezervasyonBitis'])).nonNulls.fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final expiry = LiveJson.date(j['rezervasyonBitis']) ?? fromItems ?? expiresAt;
    // Yalnız bekleme listesine gidecek kalem varsa süre yoktur (sunucuda bu kalemlerin süresi dolmaz).
    final held = items.any((i) => !i.waitlist);
    return Cart(items: items, expiresAt: held ? expiry : null, serverTime: LiveJson.date(j['sunucuZamani']), holdMinutes: holdMinutes);
  }

  /// `SepeteEklemeSonucu` → [CartHold]. `rezervasyonBitis` yoksa yer tutulamamıştır (kontenjan dolu): kalem
  /// sepette durur, onayda `beklemeyeDus` ile bekleme listesine yazılır ya da düşer (`SepetServisi`).
  static CartHold hold(Map<String, dynamic> j, {required DateTime now}) {
    final expiry = LiveJson.date(j['rezervasyonBitis']);
    return CartHold(cartItemId: LiveJson.str(j, 'kalemId'), expiresAt: expiry, serverTime: now, waitlist: expiry == null);
  }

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

/// `GET programlar/{id}` (`ProgramDetayDto`: `gruplar`, `basvuruFormu`, `onayMaddeleri`) + profil + çocuklar →
/// [ProgramApplication]; `rezervasyon/on-denetim` (`OnDenetimSonucu`) → [Precheck].
abstract final class ProgramApplicationMappers {
  /// Sorudaki yanıt anahtarı öneki (`BasvuruFormuYonetimi.SoruOnEki`).
  static const questionPrefix = 'soru:';

  /// Sorularda sunucu sınırı.
  static const questionMaxLength = 500;

  static ApplicationFieldType questionType(String tip) => switch (tip) {
    'SECIM' => ApplicationFieldType.choice,
    'EVET_HAYIR' => ApplicationFieldType.yesNo,
    _ => ApplicationFieldType.text,
  };

  static String _hhmm(Object? v) {
    final s = v?.toString() ?? '';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  static List<String> _strings(Object? v) => [for (final o in (v as List?) ?? const []) o.toString()];

  static ApplicationGroup group(Map<String, dynamic> g) {
    final note = (g['notu'] as String?)?.trim() ?? '';
    return ApplicationGroup(
      id: LiveJson.str(g, 'grupId'),
      name: LiveJson.str(g, 'ad'),
      days: [for (final d in (g['dersGunleri'] as List?) ?? const []) (d as num).toInt()],
      start: _hhmm(g['baslangicSaati']),
      end: _hhmm(g['bitisSaati']),
      note: note.isEmpty ? null : note,
      left: LiveJson.integer(g, 'kalanKontenjan'),
      waitlistOpen: LiveJson.flag(g, 'beklemeListesiAcikMi'),
    );
  }

  /// Sabit alanlar (anahtar = alan adı, seçenek varsa seçim) ve sorular (anahtar = `soru:{soruId}`).
  static List<ApplicationField> fields(Map<String, dynamic>? form) {
    if (form == null) return const [];
    return [
      for (final a in LiveJson.maps(form['alanlar']))
        ApplicationField(
          key: LiveJson.str(a, 'alan'),
          label: LiveJson.str(a, 'etiket'),
          required: LiveJson.flag(a, 'zorunlu'),
          maxLength: LiveJson.integer(a, 'azamiUzunluk', questionMaxLength),
          type: _strings(a['secenekler']).isEmpty ? ApplicationFieldType.text : ApplicationFieldType.choice,
          options: _strings(a['secenekler']),
        ),
      for (final q in LiveJson.maps(form['sorular']))
        ApplicationField(
          key: '$questionPrefix${LiveJson.str(q, 'soruId')}',
          label: LiveJson.str(q, 'metin'),
          required: LiveJson.flag(q, 'zorunlu'),
          maxLength: questionMaxLength,
          type: questionType(LiveJson.str(q, 'tip')),
          options: _strings(q['secenekler']),
        ),
    ];
  }

  static ApplicationConsent consent(Map<String, dynamic> m) => ApplicationConsent(
    id: LiveJson.str(m, 'maddeId'),
    title: LiveJson.str(m, 'baslik'),
    body: LiveJson.str(m, 'icerik'),
    required: LiveJson.flag(m, 'zorunlu'),
    hash: LiveJson.str(m, 'metinHash'),
  );

  static ProgramApplication application(Map<String, dynamic> p, {Map<String, dynamic>? profile, List<Map<String, dynamic>> children = const []}) {
    final code = LiveJson.str(p, 'kategoriKodu').toUpperCase();
    return ProgramApplication(
      programId: LiveJson.str(p, 'id'),
      title: LiveJson.str(p, 'ad'),
      facilityName: LiveJson.str(p, 'tesisAdi'),
      left: (p['kalanKontenjan'] as num?)?.toInt(),
      waitlistOpen: LiveJson.flag(p, 'beklemeListesiAcikMi'),
      // TODO(varsayım): yüzme beyanı kriteri detayda dönmüyor; seans ekranıyla aynı kural (yüzme kategorisi/branşı).
      requiresSwimConfirmation: code.contains('YUZME') || LiveJson.str(p, 'sporDaliSlug').toLowerCase().contains('yuz'),
      // `ProgramDetayDto.KayitModeli` (SEANS | DONEMLIK | DAVETLI); yoksa eski sunucu → dönemlik.
      sessionSale: LiveJson.str(p, 'kayitModeli').toUpperCase() == 'SEANS',
      groups: LiveJson.maps(p['gruplar']).map(group).toList(),
      fields: fields((p['basvuruFormu'] as Map?)?.cast<String, dynamic>()),
      consents: LiveJson.maps(p['onayMaddeleri']).map(consent).toList(),
      participants: [
        if (profile != null) SessionMappers.participant(profile, relation: Relation.self),
        ...children.map((c) => SessionMappers.participant(c, relation: Relation.child)),
      ],
    );
  }

  static PrecheckItem _precheckItem(Map<String, dynamic> m) =>
      PrecheckItem(code: LiveJson.str(m, 'kod'), message: LiveJson.str(m, 'mesaj'), action: m['eylem'] as String?);

  /// `OnDenetimSonucu {engel, uyarilar, nedenler: [UygunlukNedeni {kod, mesaj, eylem}]}`.
  static Precheck precheck(Map<String, dynamic> j) {
    final block = (j['engel'] as Map?)?.cast<String, dynamic>();
    return Precheck(
      block: block == null ? null : _precheckItem(block),
      warnings: LiveJson.maps(j['uyarilar']).map(_precheckItem).toList(),
      reasons: LiveJson.maps(j['nedenler']).map(_precheckItem).where((r) => r.message.isNotEmpty).toList(),
    );
  }
}

/// `KatilimSartlariDto {yas, maddeler, ucretMuafiyeti, veliKaydi: {ucret}}` → [ProgramConditions].
abstract final class ConditionMappers {
  static ProgramConditions conditions(Map<String, dynamic> j) {
    final parent = (j['veliKaydi'] as Map?)?.cast<String, dynamic>();
    return ProgramConditions(
      age: (j['yas'] as num?)?.toInt(),
      items: LiveJson.maps(j['maddeler']).map(item).toList(),
      feeExemption: j['ucretMuafiyeti'] as String?,
      parentFee: parent == null ? null : LiveJson.number(parent, 'ucret').toDouble(),
    );
  }

  /// `SartMaddesiDto`. `zorunlu` = uygulama ENGELLE.
  static ConditionItem item(Map<String, dynamic> m) => ConditionItem(
    id: LiveJson.str(m, 'kriterId'),
    type: LiveJson.str(m, 'tip'),
    required: LiveJson.flag(m, 'zorunlu'),
    title: LiveJson.str(m, 'baslik'),
    message: LiveJson.str(m, 'mesaj'),
    ageMin: (m['yasAlt'] as num?)?.toInt(),
    ageMax: (m['yasUst'] as num?)?.toInt(),
    status: switch (m['durum']) {
      'SAGLANIYOR' => ConditionStatus.met,
      'EKSIK' => ConditionStatus.missing,
      _ => null,
    },
    declarations: [
      for (final b in LiveJson.maps(m['beyanlar']))
        if (LiveJson.str(b, 'kod').isNotEmpty) ConditionDeclaration(code: LiveJson.str(b, 'kod'), text: LiveJson.str(b, 'metin')),
    ],
    documentType: m['belgeTuru'] as String?,
    declarationReplacesDocument: LiveJson.flag(m, 'beyanBelgeyeDenk'),
    action: m['eylem'] as String?,
  );
}

/// `KayitDto` → [Application]; `kayitlarim/{id}/iptal` (204) → [CancelResult]; `kayitlarim/{id}/qr` → [ApplicationTicket].
abstract final class ApplicationMappers {
  /// `BeklemeTeklifiDto {id, kayitId, programId, programAdi, tesisAdi, teklifTarihi, sonYanitZamani, grupId, grupAdi}`.
  static WaitlistOffer offer(Map<String, dynamic> j) => WaitlistOffer(
    id: LiveJson.str(j, 'id'),
    applicationId: LiveJson.str(j, 'kayitId'),
    title: LiveJson.str(j, 'programAdi'),
    place: LiveJson.str(j, 'tesisAdi'),
    group: LiveJson.str(j, 'grupAdi'),
    deadline: LiveJson.date(j['sonYanitZamani']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );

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
    final escort = LiveJson.flag(j, 'veliKaydiMi')
        ? Escort.parent
        : LiveJson.flag(j, 'veliEsligi') || j['veliKaydiId'] != null
        ? Escort.child
        : Escort.none;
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
      // Giriş QR'ı yalnız onaylı kayıtta (web `/bilet/{kayitId}` ile aynı); süreli olduğu için açılınca üretilir.
      ticketOnDemand: LiveJson.str(j, 'durum') == 'ONAYLANDI',
      // Veli kaydı tek başına iptal edilemez (`kayit.veli_kaydi_iptal_edilemez`); çocuğun kaydıyla kapanır.
      canCancel: active && escort != Escort.parent,
      cancelKind: switch (st) {
        ApplicationStatus.waitlist => CancelKind.withdraw,
        ApplicationStatus.pendingPayment => CancelKind.cancel,
        _ => CancelKind.request,
      },
      sourceType: ApplicationSource.service,
      sourceId: programId,
      childId: j['cocukId'] as String?,
      tile: LiveJson.tile(programId),
      icon: 'wave',
      escort: escort,
    );
  }

  static bool matchesFilter(Application a, String? status) => switch (status) {
    'active' => a.isActive,
    'past' => !a.isActive,
    _ => true,
  };

  /// `QrUretimSonucu` → [ApplicationTicket]; üretilemediyse (`basarili: false`) null.
  static ApplicationTicket? ticket(Map<String, dynamic> j) {
    final code = j['kod'] as String?;
    if (!LiveJson.flag(j, 'basarili', true) || code == null || code.isEmpty) return null;
    return ApplicationTicket(
      qrToken: code,
      code: code.length > 4 ? code.substring(code.length - 4) : code,
      validUntil: LiveJson.date(j['gecerlilik']),
    );
  }

  /// QR üretilemedi (`basarili: false`): sunucunun gerekçesi (ör. ödeme henüz kesinleşmedi).
  static ({String code, String message}) ticketFailure(Map<String, dynamic> j) =>
      (code: LiveJson.str(j, 'hataKodu', 'kayit.qr_yok'), message: LiveJson.str(j, 'mesaj'));

  static String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
}
