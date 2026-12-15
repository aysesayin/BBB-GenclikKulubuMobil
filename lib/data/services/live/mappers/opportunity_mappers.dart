import 'package:intl/intl.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../models/home/home_items.dart';
import '../../../models/map/map_pin.dart';
import '../../../models/opportunities/claim.dart';
import '../../../models/opportunities/counter_use.dart';
import '../../../models/opportunities/opportunity.dart';
import '../../../models/search/search_result.dart';
import 'content_mappers.dart';

/// Canlı Fırsatlar modülü DTO'ları (`FirsatOzeti`, `FirsatDetayi`, `FirsatKategoriSayisi`, `FirsatTalebiSonucu`,
/// `FirsatimOzeti`) → mobil fırsat modelleri. Web sitesiyle aynı sözleşme (`firsatlar`, `firsatlarim`).
abstract final class OpportunityMappers {
  static String _str(Object? v) => ContentMappers.str(v).trim();
  static String? _opt(Object? v) {
    final s = _str(v);
    return s.isEmpty ? null : s;
  }

  static int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
  static double? _dbl(Object? v) => v == null ? null : ContentMappers.dbl(v);
  static DateTime? _time(Object? v) => _opt(v) == null ? null : DateTime.tryParse(_str(v));

  static Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
  static List<String> _lines(Object? v) => [
    for (final s in (v as List?) ?? const <Object?>[])
      if (_str(s).isNotEmpty) _str(s),
  ];

  /// Görsel adresleri sunucuya göreli gelir (`/api/v1/medya/{id}/icerik?boy=800`) → API kökünde tam adres.
  static String? mediaUrl(Object? v) {
    final s = _opt(v);
    if (s == null) return null;
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    return Uri.parse(ApiConfig.liveBaseUrl).resolve(s).toString();
  }

  /// Kategori kimliği sunucunun enum adıdır (`ULASIM` …): liste süzgecinde aynen geri gönderilir.
  /// Ad, ikon ve ton sitedeki çiplerle aynı sırada; ekranda ad yerelleştirilir (`oppCategoryName`).
  static const _categories = <String, (String label, String icon, int tone)>{
    'ULASIM': ('Ulaşım', 'bus', 3),
    'EGLENCE': ('Eğlence', 'game', 1),
    'YEMEK': ('Yemek', 'food', 6),
    'KITAP': ('Kitap', 'book', 4),
    'EGITIM': ('Eğitim', 'cap', 2),
    'SPOR': ('Spor', 'ball', 5),
    'TEKNOLOJI': ('Teknoloji', 'phone', 3),
    'GUZELLIK': ('Güzellik', 'sparkle', 1),
    'SAGLIK': ('Sağlık', 'health', 2),
    'ALISVERIS': ('Alışveriş', 'bag', 6),
    'TURIZM': ('Turizm', 'globe', 4),
  };

  static String categoryLabel(String id) => _categories[id]?.$1 ?? id;

  /// Kategorinin ikon anahtarı (`OppIcons.byKey`); bilinmeyen kategori → boş.
  static String categoryIcon(String id) => _categories[id]?.$2 ?? '';
  static int _tone(String category) => _categories[category]?.$3 ?? ContentMappers.toneIndex(category);

  /// `[{kategori, firsatSayisi}]`: fırsatı olmayan kategori gösterilmez; en çok fırsatı olan önce (eşitlikte site sırası).
  static List<OpportunityCategory> categories(Object? data) {
    final rows = [
      for (final j in (data as List?) ?? const <Object?>[])
        if (_map(j) case final m when _str(m['kategori']).isNotEmpty && (_int(m['firsatSayisi']) ?? 0) > 0) m,
    ];
    final order = [for (var i = 0; i < rows.length; i++) i]
      ..sort((a, b) {
        final c = (_int(rows[b]['firsatSayisi']) ?? 0).compareTo(_int(rows[a]['firsatSayisi']) ?? 0);
        return c != 0 ? c : a.compareTo(b);
      });
    return [for (var rank = 0; rank < order.length; rank++) _category(_str(rows[order[rank]]['kategori']), rank)];
  }

  static OpportunityCategory _category(String id, int rank) {
    final meta = _categories[id];
    return OpportunityCategory(
      id: id,
      label: meta?.$1 ?? id,
      icon: meta?.$2 ?? 'grid',
      tone: meta?.$3 ?? ContentMappers.toneIndex(id),
      usageRank: rank,
    );
  }

  /// `KASADA_QR` → QR + 6 haneli yedek kod; `KISIYE_OZEL_KOD` ve `ORTAK_KOD` → kopyalanan kod.
  static ClaimType claimType(Object? v) => _str(v).toUpperCase() == 'KASADA_QR' ? ClaimType.qr : ClaimType.code;

  /// 650 → "650 m", 2400 → "2,4 km" (sunucu metinleri gibi Türkçe).
  static String distance(int meters) {
    if (meters < 1000) return '${(meters / 10).round() * 10} m';
    return '${NumberFormat('0.#', 'tr').format(meters / 1000)} km';
  }

  /// `FirsatOzeti` (liste kartı) ya da `FirsatDetayi`nın liste alanları.
  static Opportunity summary(Map<String, dynamic> j, {Set<String> favorites = const {}}) {
    final id = _str(j['id']);
    final partner = _map(j['isOrtagi']);
    final category = _str(j['kategori']);
    final meters = _int(j['mesafeMetre']);
    final total = _int(j['stok']);
    return Opportunity(
      id: id,
      title: _str(j['baslik']),
      brand: _str(partner['ad']),
      logoText: _str(partner['logoMetni']),
      logoUrl: mediaUrl(partner['logoUrl']),
      imageUrl: mediaUrl(j['gorselUrl']),
      categoryId: category,
      discountLabel: _str(j['indirimEtiketi']),
      claimType: claimType(j['kullanimModeli']),
      locationLabel: meters != null ? distance(meters) : _str(j['konumEtiketi']),
      distanceMeters: meters,
      endsAt: _time(j['bitisAni']),
      // Stok boş = sınırsız → 0/0 (çubuk dolu, "Sınırsız").
      stockRemaining: total == null ? 0 : (_int(j['kalanStok']) ?? total),
      stockTotal: total ?? 0,
      isFavorite: favorites.contains(id),
      isNew: j['yeniMi'] == true,
      // Yalnız KASADA_QR: kasada okutunca kazanılan BU'AN (boş = ücretsiz, ödülsüz).
      buanReward: _int(j['buanKazanim']) ?? 0,
      tone: _tone(category),
    );
  }

  /// Harita "Fırsatlar" katmanı: `FirsatDetayi` listesi → koordinatlı her şube bir iğne (tasarımdaki gibi etiket
  /// iğnesi, pembe). Ad "İş ortağı indirim", alt satır "Fırsat başlığı · şube"; dokununca fırsat detayı açılır.
  /// Çipler iğnesi olan fırsat kategorilerinden, sitedeki kategori sırasıyla.
  static MapPinsData mapPins(List<Map<String, dynamic>> details) {
    final pins = <MapPin>[];
    final cats = <String>{};
    for (final j in details) {
      final o = summary(j);
      if (o.id.isEmpty) continue;
      var n = 0;
      for (final b in (j['subeler'] as List?) ?? const <Object?>[]) {
        final m = _map(b);
        final lat = _dbl(m['enlem']), lng = _dbl(m['boylam']);
        if (lat == null || lng == null) continue;
        if (o.categoryId.isNotEmpty) cats.add(o.categoryId);
        pins.add(
          MapPin(
            id: 'opp-${o.id}-${n++}',
            layer: MapLayer.opportunities,
            name: [o.brand, o.discountLabel].where((s) => s.isNotEmpty).join(' '),
            lat: lat,
            lng: lng,
            categoryId: o.categoryId,
            subtitle: [o.title, _str(m['ad'])].where((s) => s.isNotEmpty).join(' · '),
            color: 'hotFill',
            tone: 'tile${o.tone.clamp(1, 6)}',
            icon: 'tag',
            targetId: o.id,
          ),
        );
      }
    }
    final order = _categories.keys.toList();
    int rank(String id) => order.contains(id) ? order.indexOf(id) : order.length;
    final sorted = cats.toList()..sort((a, b) => rank(a).compareTo(rank(b)));
    const colors = ['hotFill', 'primary', 'cta', 'buanFill', 'secondary', 'teal'];
    return MapPinsData(
      pins: pins,
      categories: [
        for (final id in sorted) MapCategory(id: id, label: categoryLabel(id), color: colors[(_tone(id) - 1).clamp(0, 5)]),
      ],
    );
  }

  /// `POST firsatlar/okut` yanıtı (kasada okutma).
  static CounterUse counterUse(Map<String, dynamic> j) => CounterUse(
    useId: _str(j['talepId']),
    opportunityId: _str(j['firsatId']),
    title: _str(j['firsatBasligi']),
    partnerName: _str(j['isOrtagiAdi']),
    discountLabel: _str(j['indirimEtiketi']),
    usedAt: _time(j['kullanimAni']) ?? DateTime.now(),
    buanReward: switch (_int(j['buanKazanim'])) {
      final n? when n > 0 => n,
      _ => null,
    },
    repeat: j['tekrarMi'] == true,
  );

  /// Arama sonucu: başlık + "İş ortağı · indirim".
  static SearchResult searchResult(Map<String, dynamic> j) {
    final o = summary(j);
    return SearchResult(
      id: o.id,
      type: SearchResultType.opportunity,
      title: o.title,
      subtitle: [o.brand, o.discountLabel].where((s) => s.isNotEmpty).join(' · '),
    );
  }

  /// Keşfet "Sana Özel Fırsatlar" kartı. Bitişi olmayan fırsatta kalan gün yok ("Süresiz").
  static HomeDeal homeDeal(Map<String, dynamic> j, {DateTime? now}) {
    final o = summary(j);
    return HomeDeal(
      id: o.id,
      brand: o.brand,
      logo: o.logoText,
      badge: o.discountLabel,
      title: o.title,
      daysLeft: o.daysLeft(now ?? DateTime.now()),
      tone: o.tone,
      categoryId: o.categoryId,
    );
  }

  /// `FirsatDetayi`. Uygunluk yalnız oturum açıkken gelir; gelmezse uygun sayılır (asıl denetim talepte).
  static OpportunityDetail detail(Map<String, dynamic> j, {Set<String> favorites = const {}}) {
    final s = summary(j, favorites: favorites);
    final fit = j['uygunluk'] is Map ? _map(j['uygunluk']) : null;
    final branches = [
      for (final b in (j['subeler'] as List?) ?? const <Object?>[])
        if (_map(b) case final m when _str(m['ad']).isNotEmpty) m,
    ];
    // Konum verildiyse en yakın şube; yoksa iş ortağının sıraladığı ilk şube.
    if (branches.any((b) => _int(b['mesafeMetre']) != null)) {
      branches.sort((a, b) => (_int(a['mesafeMetre']) ?? 1 << 30).compareTo(_int(b['mesafeMetre']) ?? 1 << 30));
    }
    final first = branches.firstOrNull;
    final meters = first == null ? null : _int(first['mesafeMetre']);
    final eligible = fit == null || fit['uygunMu'] != false;
    return OpportunityDetail(
      summary: s,
      categoryName: categoryLabel(s.categoryId),
      bannerUrl: mediaUrl(j['bannerUrl']) ?? s.imageUrl,
      partnerTitle: _opt(j['isOrtagiUnvani']),
      website: _opt(j['isOrtagiWebAdresi']),
      description: _opt(j['aciklama']),
      partnerDescription: _opt(j['isOrtagiAciklamasi']),
      codeValidityHours: _int(j['kodGecerlilikSaati']),
      perPersonLimit: _int(j['kisiBasiLimit']) ?? 0,
      remainingClaims: _int(fit?['kalanHak']) ?? _int(j['kalanHak']),
      minAge: _int(j['enDusukYas']),
      maxAge: _int(j['enYuksekYas']),
      buanReward: s.buanReward,
      steps: _lines(j['nasilKullanilir']),
      conditions: _lines(j['kosullar']),
      branch: first == null
          ? null
          : OpportunityBranch(
              name: _str(first['ad']),
              address: _opt(first['adres']),
              distanceLabel: meters == null ? '' : distance(meters),
              hours: _str(first['calismaSaatleri']),
              lat: _dbl(first['enlem']),
              lng: _dbl(first['boylam']),
            ),
      eligible: eligible,
      ineligibleReason: eligible ? null : _opt(fit['mesaj']),
      isClaimed: _opt(fit?['aktifTalepId']) != null,
    );
  }

  /// `FirsatTalebiSonucu`. Marka / başlık sonuçta yok: talep edilen fırsatın detayından ([about]) doldurulur.
  static ClaimResult claim(Map<String, dynamic> j, {Opportunity? about}) {
    final type = claimType(j['kullanimModeli']);
    final code = _str(j['kod']);
    return ClaimResult(
      opportunityId: _str(j['firsatId']).isEmpty ? (about?.id ?? '') : _str(j['firsatId']),
      type: type,
      code: type == ClaimType.code ? code : null,
      qr: type == ClaimType.qr ? code : null,
      pin: type == ClaimType.qr ? _opt(j['yedekKod']) : null,
      expiresAt: _time(j['sonKullanmaAni']),
      showQr: type == ClaimType.code && j['kodQrGosterilir'] == true,
      brand: about?.brand ?? '',
      logoText: about?.logoText ?? '',
      logoUrl: about?.logoUrl,
      title: about?.title ?? '',
    );
  }

  /// `FirsatimOzeti` → cüzdan satırı. Kod yalnız `AKTIF`te gelir; o zaman bilet de kurulur.
  static WalletItem walletItem(Map<String, dynamic> j) {
    final status = switch (_str(j['durum']).toUpperCase()) {
      'AKTIF' => WalletStatus.active,
      'KULLANILDI' => WalletStatus.used,
      _ => WalletStatus.expired,
    };
    final type = claimType(j['kullanimModeli']);
    final code = _opt(j['kod']);
    final expires = _time(j['sonKullanmaAni']);
    final opportunityId = _str(j['firsatId']);
    final brand = _str(j['isOrtagiAdi']);
    final logoText = _str(j['logoMetni']);
    final logoUrl = mediaUrl(j['logoUrl']);
    final title = _str(j['baslik']);
    return WalletItem(
      id: _str(j['talepId']),
      opportunityId: opportunityId,
      brand: brand,
      logoText: logoText,
      logoUrl: logoUrl,
      discountLabel: _str(j['indirimEtiketi']),
      title: title,
      tone: ContentMappers.toneIndex(opportunityId),
      status: status,
      expiresAt: expires,
      usedAt: _time(j['kullanimAni']),
      claim: status != WalletStatus.active || code == null
          ? null
          : ClaimResult(
              opportunityId: opportunityId,
              type: type,
              code: type == ClaimType.code ? code : null,
              qr: type == ClaimType.qr ? code : null,
              pin: type == ClaimType.qr ? _opt(j['yedekKod']) : null,
              expiresAt: expires,
              showQr: type == ClaimType.code && j['kodQrGosterilir'] == true,
              brand: brand,
              logoText: logoText,
              logoUrl: logoUrl,
              title: title,
            ),
    );
  }
}
