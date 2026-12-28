import '../../../models/services/benefits.dart';
import '../../../models/services/cart.dart';
import '../../../models/services/program_application.dart';
import '../../../models/services/program_conditions.dart';
import '../../../models/services/session.dart';
import 'registration_mappers.dart';
import 'services_mappers.dart';

// `ApplicationMappers` ayrı dosyada; onu buradan import eden dosyalar değişmez.
export 'application_mappers.dart';

/// `rezervasyon` (SepetDto), `rezervasyon/onayla` (CheckoutSonucu), `indirimlerim`, `kuponlarim` → mevcut sepet modelleri.
abstract final class CartMappers {
  static const selfType = 'KENDISI';

  /// Sorgudaki ₺ tutarı: ondalık ayracı nokta, en çok iki hane ("1000", "149.9").
  static String amountParam(num v) {
    final kurus = (v * 100).round();
    if (kurus % 100 == 0) return '${kurus ~/ 100}';
    return (kurus / 100).toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  }

  /// `IndirimOnizlemeDto {indirimsizFiyat, toplamIndirim, nihaiFiyat, indirimler: [{kod, ad, tutar}], tavanUygulandi}`.
  /// Tutar sayı ya da metin gelebilir; kodsuz ve sıfır tutarlı satır atılır.
  static DiscountPreview discountPreview(Map<String, dynamic> j) => DiscountPreview(
    listPrice: _money(j['indirimsizFiyat']),
    totalDiscount: _money(j['toplamIndirim']),
    finalPrice: _money(j['nihaiFiyat']),
    capped: j['tavanUygulandi'] == true,
    lines: [
      for (final i in LiveJson.maps(j['indirimler']))
        if (LiveJson.str(i, 'kod').isNotEmpty && _money(i['tutar']) > 0)
          DiscountLine(code: LiveJson.str(i, 'kod'), name: LiveJson.str(i, 'ad').trim(), amount: _money(i['tutar'])),
    ],
  );

  static num _money(Object? v) => switch (v) {
    final num n => n,
    final String s => num.tryParse(s.trim()) ?? 0,
    _ => 0,
  };

  /// Kontenjan dolu, yer tutulamamış kalem (`SepetKalemDurumu`).
  static const quotaFull = 'KONTENJAN_DOLDU';

  /// TODO(varsayım): yüzme beyanı anahtarı kriter parametresindeki beceri adı (`YUZME_BILEN`).
  static const swimDeclarationKey = 'YUZME_BILEN';

  /// `TemelDegerlendiriciler` beyan anahtarları; değer `"true"`.
  static const healthDeclarationKey = 'SAGLIK_BEYANI';
  static const parentConsentKey = 'VELI_IZNI';

  /// `SepeteEkleCommand` gövdesi (etkinlik başvurusu da kullanır). [selfId] dışındaki katılımcı `cocukId` olur.
  /// Beyanlar katılım şartlarından ([ApplicationSubmission.declarations]); şartlar alınamadıysa sabit kutulardan.
  static Map<String, dynamic> holdBody(ApplicationSubmission s, {required String? selfId}) {
    final beyanlar = {
      if (s.health) healthDeclarationKey: 'true',
      if (s.parentConsent) parentConsentKey: 'true',
      if (s.swimConfirmed) swimDeclarationKey: 'true',
      for (final code in s.declarations) code: 'true',
    };
    return {
      'programId': s.programId,
      if (s.participantId != selfId && s.participantId.isNotEmpty) 'cocukId': s.participantId,
      'grupId': ?s.groupId,
      if (s.sessionSale) 'seansId': ?s.sessionId,
      if (beyanlar.isNotEmpty) 'beyanlar': beyanlar,
      if (s.answers.isNotEmpty) 'basvuruYanitlari': s.answers,
      if (s.consents.isNotEmpty) 'onayKabulleri': s.consents,
      if (s.documents.isNotEmpty) 'istenenBelgeler': s.documents,
    };
  }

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
      end: LiveJson.date(k['bitisTarihi']),
      groupName: LiveJson.str(k, 'grupAdi').trim(),
      participantName: LiveJson.str(k, 'katilimciAdi'),
      forSelf: LiveJson.str(k, 'kimIcinTip') == selfType,
      childId: switch (k['cocukId']) { final String id when id.isNotEmpty => id, _ => null },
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
  /// `yer tut` yanıtından servisin hatırladığı değer) ve `sunucuZamani` (yoksa [now]: servisin yanıt başlığından
  /// türettiği sunucu saati) → [Cart.expiresAt] / [Cart.serverTime].
  static Cart cart(Map<String, dynamic> j, {DateTime? expiresAt, int holdMinutes = 5, DateTime? now}) {
    final kalemler = LiveJson.maps(j['kalemler']);
    final items = kalemler.map(item).toList();
    final fromItems = kalemler.map((k) => LiveJson.date(k['rezervasyonBitis'])).nonNulls.fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final expiry = LiveJson.date(j['rezervasyonBitis']) ?? fromItems ?? expiresAt;
    // Yalnız bekleme listesine gidecek kalem varsa süre yoktur (sunucuda bu kalemlerin süresi dolmaz).
    final held = items.any((i) => !i.waitlist);
    return Cart(items: items, expiresAt: held ? expiry : null, serverTime: LiveJson.date(j['sunucuZamani']) ?? now, holdMinutes: holdMinutes);
  }

  /// `SepeteEklemeSonucu` → [CartHold]. `rezervasyonBitis` yoksa yer tutulamamıştır (kontenjan dolu): kalem
  /// sepette durur, onayda `beklemeyeDus` ile bekleme listesine yazılır ya da düşer (`SepetServisi`).
  /// [CartHold.serverTime]: `sunucuZamani`, yoksa [now] (servisin `Date` başlığından kurduğu saat; başlık yoksa cihaz saati).
  static CartHold hold(Map<String, dynamic> j, {DateTime? now}) {
    final expiry = LiveJson.date(j['rezervasyonBitis']);
    return CartHold(
      cartItemId: LiveJson.str(j, 'kalemId'),
      expiresAt: expiry,
      serverTime: LiveJson.date(j['sunucuZamani']) ?? now,
      waitlist: expiry == null,
    );
  }

  /// `CheckoutSonucu` kalemlerinden ödeme bekleyen kayıtlar, sunucunun sırasıyla (`odeme/baslat` girdileri). Her kayıt
  /// ayrı ödenir: veli eşliğinde çocuğun ve eşlik eden velinin kaydı ikisi de ödeme bekleyebilir.
  static List<String> paymentPendingIds(Map<String, dynamic> checkout) => [
    for (final k in LiveJson.maps(checkout['kalemler']))
      if (LiveJson.flag(k, 'odemeBekliyor') && LiveJson.str(k, 'kayitId').isNotEmpty) LiveJson.str(k, 'kayitId'),
  ];

  /// Hiç tamamlanan/beklemeye düşen yoksa ilk kalemin hata mesajı (ConflictException için).
  static ({String code, String message})? failure(Map<String, dynamic> checkout) {
    if (LiveJson.integer(checkout, 'tamamlananSayisi') + LiveJson.integer(checkout, 'beklemeyeDusenSayisi') > 0) return null;
    final first = LiveJson.maps(checkout['kalemler']).firstOrNull;
    return (code: LiveJson.str(first ?? const {}, 'durum', 'BASARISIZ'), message: LiveJson.str(first ?? const {}, 'mesaj'));
  }

  /// Ödeme gerekmeyen (ücretsiz / bekleme listesi) onay → [CheckoutStatus.paid].
  static CheckoutResult checkoutWithoutPayment(Map<String, dynamic> checkout) {
    final first = LiveJson.maps(checkout['kalemler']).firstOrNull;
    return withReview(
      CheckoutResult(orderId: (first?['kayitId'] as String?) ?? LiveJson.str(checkout, 'sepetId'), status: CheckoutStatus.paid),
      checkout,
    );
  }

  /// Onay yanıtındaki belge incelemesi (`KalemSonucu.belgeIncelemede`) sonuca işlenir; ücretli mi, kalemin `tutar`ından.
  static CheckoutResult withReview(CheckoutResult r, Map<String, dynamic> checkout) {
    final review = documentReview(LiveJson.maps(checkout['kalemler']));
    return r.copyWith(documentReview: review.any, paymentAfterReview: review.paid);
  }

  /// Kalemlerden belge incelemesine giren var mı ([any]) ve ücretli mi ([paid]: muafiyette `tutar` 0'dır).
  static ({bool any, bool paid}) documentReview(Iterable<Map<String, dynamic>> items) {
    final review = items.where((k) => LiveJson.flag(k, 'belgeIncelemede'));
    return (any: review.isNotEmpty, paid: review.any((k) => _money(k['tutar']) > 0));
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
      // Kısmen kullanılmış tutar kuponunda kalan değer (karar 0007).
      value: j['kalanTutar'] != null && LiveJson.str(j, 'tip') != 'YUZDE' ? LiveJson.number(j, 'kalanTutar') : LiveJson.number(j, 'deger'),
      used: !LiveJson.flag(j, 'kullanilabilirMi', true),
    );
  }

  /// `bakiyem` + `kuponlarim` → [CouponWallet] (bakiye = cüzdan; kuponlar liste).
  /// `kullanilabilir` (`bakiyem?programId=`: o programın kurumu + genel bakiye) varsa o, yoksa toplam `bakiye`.
  static CouponWallet wallet({Map<String, dynamic>? bakiye, List<Map<String, dynamic>> kuponlar = const []}) {
    final b = bakiye ?? const <String, dynamic>{};
    return CouponWallet(
      balance: _money(b['kullanilabilir'] ?? b['bakiye']),
      items: kuponlar.map(coupon).toList(),
    );
  }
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

  /// Programın ders tarihleri (`dersTarihleri`, "yyyy-MM-dd"), sıralı.
  static List<DateTime> lessonDates(Map<String, dynamic> p) =>
      [for (final s in (p['dersTarihleri'] as List?) ?? const []) ?DateTime.tryParse(s.toString())]..sort();

  /// Programın cinsiyet kuralı (`uygunluk.cinsiyetSiniri`: `KADIN` | `ERKEK` | `HEPSI`); yoksa null.
  static String? programGender(Map<String, dynamic> p) => (p['uygunluk'] as Map?)?['cinsiyetSiniri'] as String?;

  /// Seansın etkin cinsiyet kuralı (sunucu `SeansKriterleri` düzeni): seansa özel `cinsiyet` programınkinin yerine
  /// geçer, `cinsiyetHerkes` programınkini kaldırır; ikisi de yoksa [program]ın kuralı.
  static Gender groupGender(Map<String, dynamic> g, {String? program}) {
    final own = g['cinsiyet'] as String?;
    final rule = own ?? (LiveJson.flag(g, 'cinsiyetHerkes') ? null : program);
    return switch (rule?.toUpperCase()) {
      'KADIN' => Gender.female,
      'ERKEK' => Gender.male,
      _ => Gender.mixed,
    };
  }

  /// [programLessons] programın ders tarihleri: grubun günlerine düşenler grubun dersleri sayılır.
  /// [programGender] programın cinsiyet kuralı ([ProgramApplicationMappers.programGender]).
  static ApplicationGroup group(Map<String, dynamic> g, {List<DateTime> programLessons = const [], String? programGender}) {
    final note = (g['notu'] as String?)?.trim() ?? '';
    final days = [for (final d in (g['dersGunleri'] as List?) ?? const []) (d as num).toInt()];
    final single = DateTime.tryParse(g['tarih']?.toString() ?? '');
    return ApplicationGroup(
      id: LiveJson.str(g, 'grupId'),
      name: LiveJson.str(g, 'ad'),
      days: days,
      lessonDates: single != null
          ? [single]
          : [for (final d in programLessons) if (days.isEmpty || days.contains(d.weekday)) d],
      start: _hhmm(g['baslangicSaati']),
      end: _hhmm(g['bitisSaati']),
      note: note.isEmpty ? null : note,
      left: LiveJson.integer(g, 'kalanKontenjan'),
      waitlistOpen: LiveJson.flag(g, 'beklemeListesiAcikMi'),
      minAge: LiveJson.flag(g, 'yasSiniriYok') ? null : (g['yasMin'] as num?)?.toInt(),
      maxAge: LiveJson.flag(g, 'yasSiniriYok') ? null : (g['yasMaks'] as num?)?.toInt(),
      gender: groupGender(g, program: programGender),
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
    final lessons = lessonDates(p);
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
      groups: [for (final g in LiveJson.maps(p['gruplar'])) group(g, programLessons: lessons, programGender: programGender(p))],
      fields: fields((p['basvuruFormu'] as Map?)?.cast<String, dynamic>()),
      consents: LiveJson.maps(p['onayMaddeleri']).map(consent).toList(),
      participants: [
        if (profile != null) SessionMappers.participant(profile, relation: Relation.self),
        ...children.map((c) => SessionMappers.participant(c, relation: Relation.child)),
      ],
      minAge: ((p['uygunluk'] as Map?)?['minYas'] as num?)?.toInt(),
      maxAge: ((p['uygunluk'] as Map?)?['maksYas'] as num?)?.toInt(),
      sport: LiveJson.str(p, 'sporDaliSlug'),
      categoryLabel: LiveJson.str(p, 'kategoriAdi'),
      action: RegistrationMappers.action(p['kayitEylemi']),
      paid: p['ucretliMi'] == true,
      fee: p['ucretliMi'] == true ? LiveJson.number(p, 'ucret') : 0,
      termName: LiveJson.str(p, 'donemAdi').trim(),
      startsOn: DateTime.tryParse(p['baslangicTarihi']?.toString() ?? ''),
      endsOn: DateTime.tryParse(p['bitisTarihi']?.toString() ?? ''),
      days: [for (final d in (p['dersGunleri'] as List?) ?? const []) (d as num).toInt()],
      start: _hhmm(p['baslangicSaati']),
      end: _hhmm(p['bitisSaati']),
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
        if (LiveJson.str(b, 'kod').isNotEmpty)
          ConditionDeclaration(
            code: LiveJson.str(b, 'kod'),
            text: LiveJson.str(b, 'metin'),
            customText: LiveJson.flag(b, 'ozelMetin'),
          ),
    ],
    documentType: m['belgeTuru'] as String?,
    declarationReplacesDocument: LiveJson.flag(m, 'beyanBelgeyeDenk'),
    action: m['eylem'] as String?,
  );
}
