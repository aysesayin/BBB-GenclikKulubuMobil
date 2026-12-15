import 'dart:math' as math;

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/utils/formatters.dart';
import '../../../models/home/app_link.dart';
import '../../../models/home/home_feed.dart';
import '../../../models/home/home_items.dart';
import '../../../models/map/map_pin.dart';
import '../../../models/places/place.dart';
import '../../../models/search/search_result.dart';
import 'content_mappers.dart';

/// Canlı Tesisler modülü (`TesisOzetDto`, `TesisDetayDto`) ve İçerik modülü
/// (`BlokGorunumu`/`BlokOgesi`, `IcerikOzeti`) → mobil yer / ana sayfa modelleri.
///
/// Yer kimliği olarak **slug** kullanılır: `GET tesisler/{slug}` yalnız slug kabul eder.
abstract final class PlaceMappers {
  static String id(Map<String, dynamic> j) {
    final slug = ContentMappers.str(j['slug']);
    return slug.isNotEmpty ? slug : ContentMappers.str(j['id']);
  }

  static bool hasCoordinates(Map<String, dynamic> j) => j['enlem'] is num && j['boylam'] is num;

  /// `TesisOzetDto` → [PlaceSummary]. Koordinat yoksa 0/0 (çağıran süzer); mesafe verilirse yazılır.
  static PlaceSummary summary(Map<String, dynamic> j, {int? distanceMeters}) => PlaceSummary(
    id: id(j),
    name: ContentMappers.str(j['ad']),
    lat: ContentMappers.dbl(j['enlem']) ?? 0,
    lng: ContentMappers.dbl(j['boylam']) ?? 0,
    categoryLabel: _label(j),
    tone: _look(j)?.$3 ?? 'tile5',
    icon: _look(j)?.$1 ?? 'pin',
    distanceMeters: distanceMeters,
  );

  /// Tesis kategorisi (`TesisOzetDto.kategoriler[].slug`, panelde tanımlı: Gençlik, Spor, Tiyatro…) → harita görünümü
  /// (ikon anahtarı, pin rengi, önizleme karosu). Sıra tasarımdaki çip sırasıdır; `genclik-merkezi` gibi uzun slug ön
  /// ekinden tanınır. Bilinmeyen kategori sunucudaki adıyla çip olur, rengi sırayla verilir, ikonu düz iğne.
  static const facilityKinds = <String, (String icon, String color, String tone)>{
    'tiyatro': ('theatre', 'hotFill', 'tile1'),
    'sosyal': ('social', 'cta', 'tile6'),
    'spor': ('sport', 'secondary', 'tile5'),
    'kultur': ('museum', 'buanFill', 'tile2'),
    'muze': ('museum', 'buanFill', 'tile2'),
    'galeri': ('gallery', 'primary', 'tile4'),
    'sanat': ('gallery', 'primary', 'tile4'),
    'genclik': ('youth', 'teal', 'tile3'),
  };

  static String? _kindKey(String slug) {
    for (final k in facilityKinds.keys) {
      if (slug == k || slug.startsWith('$k-')) return k;
    }
    return null;
  }

  /// `kategoriler: [{slug, ad}]` → (slug, ad) listesi, panel sırasıyla.
  static List<(String, String)> facilityCategories(Map<String, dynamic> j) => [
    for (final c in (j['kategoriler'] as List?) ?? const [])
      if (c is Map && ContentMappers.str(c['slug']).trim().isNotEmpty)
        (ContentMappers.str(c['slug']).trim(), ContentMappers.str(c['ad'], ContentMappers.str(c['slug'])).trim()),
  ];

  /// İlk tanınan kategorinin görünümü (Gençlik + Spor merkezi → gençlik ikonu).
  static (String, String, String)? _look(Map<String, dynamic> j) {
    for (final (slug, _) in facilityCategories(j)) {
      if (_kindKey(slug) case final k?) return facilityKinds[k];
    }
    return null;
  }

  /// Liste alt satırı: branşlar; branşı olmayan tesiste (gençlik merkezi) kategori adları.
  static String _label(Map<String, dynamic> j) {
    final branches = _branches(j);
    return branches.isNotEmpty ? branches.join(' · ') : facilityCategories(j).map((c) => c.$2).join(' · ');
  }

  /// `tesisler/yakinimda` kaydı (`TesisOzetDto` + `uzaklikMetre`) → [PlaceSummary].
  static PlaceSummary nearbyItem(Map<String, dynamic> j) =>
      summary(j, distanceMeters: j['uzaklikMetre'] is num ? (j['uzaklikMetre'] as num).round() : null);

  /// `tesisler` listesi + istemci haversine → mesafeye göre sıralı [PlaceSummary] listesi (koordinatsızlar elenir).
  static List<PlaceSummary> nearbyByHaversine(List<Map<String, dynamic>> facilities, {required double lat, required double lng}) =>
      facilities
          .where(hasCoordinates)
          .map((j) => summary(j, distanceMeters: distanceMeters(lat, lng, (j['enlem'] as num).toDouble(), (j['boylam'] as num).toDouble())))
          .toList()
        ..sort((a, b) => (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0));

  /// `TesisDetayDto` → [PlaceDetail]. Canlıda çalışma saati, ilçe, açık/kapalı
  /// durumu ve check-in yok → model varsayılanları.
  static PlaceDetail detail(Map<String, dynamic> j) {
    final services = _services(j);
    return PlaceDetail(
      id: id(j),
      name: ContentMappers.str(j['ad']),
      categoryLabel: services.map((s) => ContentMappers.str(s['sporDaliAdi'])).where((s) => s.isNotEmpty).toSet().join(' · '),
      kind: 'facility',
      description: ContentMappers.str(j['aciklama']),
      address: _nullable(j['adres']),
      lat: ContentMappers.dbl(j['enlem']),
      lng: ContentMappers.dbl(j['boylam']),
      gallery: [for (final g in (j['gorseller'] as List?) ?? const []) ?galleryImage(g)],
      amenities: [for (final s in services) ContentMappers.str(s['ad'])],
      contacts: contacts(j['iletisim']),
      // Canlıda check-in tesisin giriş QR'ı okutularak yapılır (`tesis-girisi`); düğme QR Okut'u açar.
      checkInEnabled: true,
    );
  }

  /// `IletisimTuru`; sunucu adı döner, sayı gelirse de (0–6, tanım sırası) tanınır.
  static const contactTypes = {
    'TELEFON': PlaceContactType.phone,
    'CEP': PlaceContactType.mobile,
    'FAKS': PlaceContactType.fax,
    'EPOSTA': PlaceContactType.email,
    'WEB': PlaceContactType.web,
    'WHATSAPP': PlaceContactType.whatsapp,
    'DIGER': PlaceContactType.other,
    '0': PlaceContactType.phone,
    '1': PlaceContactType.mobile,
    '2': PlaceContactType.fax,
    '3': PlaceContactType.email,
    '4': PlaceContactType.web,
    '5': PlaceContactType.whatsapp,
    '6': PlaceContactType.other,
  };

  /// `iletisim: [{tur, etiket, deger}]` → [PlaceContact] listesi; panel sırası korunur, değeri boş satır atlanır.
  static List<PlaceContact> contacts(Object? rows) => [
    for (final r in rows is List ? rows : const [])
      if (r is Map && ContentMappers.str(r['deger']).trim().isNotEmpty) contact(r.cast<String, dynamic>()),
  ];

  static PlaceContact contact(Map<String, dynamic> j) {
    final type = contactTypes[ContentMappers.str(j['tur']).trim().toUpperCase()] ?? PlaceContactType.other;
    final value = ContentMappers.str(j['deger']).trim();
    return PlaceContact(type: type, label: _nullable(ContentMappers.str(j['etiket']).trim()), value: value, link: contactLink(type, value));
  }

  /// Sitedeki kuralın aynısı (`panel/shared/iletisim` › `iletisimBaglantisi`): telefon/cep → `tel:`, e-posta → `mailto:`,
  /// web → yalnız geçerli https adresi, WhatsApp → `wa.me` (uluslararası biçim); faks ve diğer bağlantısız.
  static String? contactLink(PlaceContactType type, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    return switch (type) {
      PlaceContactType.phone || PlaceContactType.mobile => digits.isEmpty ? null : 'tel:${value.startsWith('+') ? '+' : ''}$digits',
      PlaceContactType.email => value.contains('@') ? 'mailto:$value' : null,
      PlaceContactType.web => _isWebAddress(value) ? value : null,
      PlaceContactType.whatsapp => digits.isEmpty ? null : 'https://wa.me/${_whatsappNumber(digits)}',
      PlaceContactType.fax || PlaceContactType.other => null,
    };
  }

  static bool _isWebAddress(String v) {
    if (!v.toLowerCase().startsWith('https://') || RegExp(r'[\s<>"]').hasMatch(v)) return false;
    return Uri.tryParse(v)?.host.contains('.') ?? false;
  }

  /// wa.me uluslararası biçim ister: 00 öneki atılır, yurt içi 0'lı (0532…) ve 10 haneli (532…) numaraya 90 eklenir.
  static String _whatsappNumber(String digits) {
    if (digits.startsWith('00')) return digits.substring(2);
    if (digits.length == 11 && digits.startsWith('0')) return '9$digits';
    if (digits.length == 10 && digits.startsWith('5')) return '90$digits';
    return digits;
  }

  static SearchResult searchResult(Map<String, dynamic> j) => SearchResult(
    id: id(j),
    type: SearchResultType.place,
    title: ContentMappers.str(j['ad']),
    subtitle: [if (ContentMappers.str(j['adres']).isNotEmpty) ContentMappers.str(j['adres']), ..._branches(j)].join(' · '),
  );

  /// "Yakınındaki Yerler" özeti + kalan tesis sayısı. Konum [at] ve koordinatlı tesis varsa en yakını ve mesafesi;
  /// yoksa ilk tesis, mesafesiz (etikette "0 m" yazmaz).
  static HomeNearby? nearby(List<Map<String, dynamic>> facilities, {(double, double)? at}) {
    if (facilities.isEmpty) return null;
    final more = facilities.length - 1;
    if (at case (final lat, final lng)) {
      final nearest = nearbyByHaversine(facilities, lat: lat, lng: lng).firstOrNull;
      if (nearest != null) {
        return HomeNearby(placeId: nearest.id, label: nearest.name, distanceMeters: nearest.distanceMeters, moreCount: more);
      }
    }
    final first = facilities.first;
    return HomeNearby(placeId: id(first), label: ContentMappers.str(first['ad']), moreCount: more);
  }

  /// `TesisOzetDto` → harita iğnesi ("Yerler" katmanı); koordinatsız tesis haritada gösterilmez → null.
  /// İkon, renk ve karo tesisin kategorisinden ([facilityKinds]); tanınmayan kategoride renk çipten gelir.
  static MapPin? mapPin(Map<String, dynamic> j) {
    if (!hasCoordinates(j)) return null;
    final label = _label(j);
    final cats = [for (final (slug, _) in facilityCategories(j)) slug];
    final look = _look(j);
    return MapPin(
      id: id(j),
      layer: MapLayer.places,
      name: ContentMappers.str(j['ad']),
      lat: (j['enlem'] as num).toDouble(),
      lng: (j['boylam'] as num).toDouble(),
      categoryId: cats.firstOrNull ?? '',
      categoryIds: cats,
      subtitle: label.isNotEmpty ? label : ContentMappers.str(j['adres']),
      color: look?.$2,
      tone: look?.$3 ?? 'tile4',
      icon: look?.$1 ?? 'pin',
      targetId: id(j),
    );
  }

  /// "Yerler" katmanı: koordinatlı tesislerin iğneleri + kategori çipleri. Çipler yalnız haritada iğnesi olan
  /// kategorilerden; tanınanlar tasarım sırasıyla (Tiyatro, Sosyal, Spor…), diğerleri ilk görülüş sırasıyla sonda.
  static MapPinsData facilityPins(List<Map<String, dynamic>> facilities) {
    final pins = <MapPin>[];
    final labels = <String, String>{};
    for (final j in facilities) {
      final pin = mapPin(j);
      if (pin == null) continue;
      pins.add(pin);
      for (final (slug, ad) in facilityCategories(j)) {
        labels.putIfAbsent(slug, () => ad);
      }
    }
    final order = facilityKinds.keys.toList();
    int rank(String slug) => switch (_kindKey(slug)) {
      final k? => order.indexOf(k),
      null => order.length,
    };
    final slugs = labels.keys.toList();
    final sorted = [...slugs]..sort((a, b) {
      final c = rank(a).compareTo(rank(b));
      return c != 0 ? c : slugs.indexOf(a).compareTo(slugs.indexOf(b));
    });
    var other = 0;
    return MapPinsData(
      pins: pins,
      categories: [
        for (final slug in sorted)
          MapCategory(
            id: slug,
            label: labels[slug]!,
            color: switch (_kindKey(slug)) {
              final k? => facilityKinds[k]!.$2,
              null => _eventColors[other++ % _eventColors.length],
            },
          ),
      ],
    );
  }

  /// Tesis detayı "Burada yapabileceklerin": bitmemiş etkinlikler başlangıca göre sıralı, en çok [limit] satır.
  /// Başlık dilden bağımsız tarih taşır (`Ad · gün.ay`); dokununca etkinlik detayı açılır.
  static List<PlaceAction> eventActions(List<Map<String, dynamic>> programs, {required DateTime today, int limit = 5}) {
    final day = DateTime(today.year, today.month, today.day);
    final upcoming = <(DateTime, Map<String, dynamic>)>[
      for (final j in programs.where(ContentMappers.isEventProgram))
        if (ContentMappers.dateTime(j['baslangicTarihi'], j['baslangicSaati']) case final start?)
          if (!(DateTime.tryParse(ContentMappers.str(j['bitisTarihi'])) ?? start).isBefore(day)) (start, j),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    String two(int v) => v.toString().padLeft(2, '0');
    return [
      for (final (start, j) in upcoming.take(limit))
        PlaceAction(
          type: PlaceActionType.event,
          title: '${ContentMappers.str(j['ad'])} · ${two(start.day)}.${two(start.month)}',
          targetId: ContentMappers.str(j['id']),
        ),
    ];
  }

  /// Kategori renkleri ve önizleme karoları (sırayla; kategori sırası sunucu yanıtındaki ilk görülüş).
  static const _eventColors = ['primary', 'cta', 'hotFill', 'secondary', 'teal', 'pink'];
  static const _eventTones = ['tile3', 'tile6', 'tile1', 'tile5', 'tile4', 'tile2'];

  /// Aynı tesisteki etkinlikler üst üste binmesin diye merkez çevresine aralık (derece, ~25 m).
  static const _eventSpread = 0.00025;

  /// "Etkinlikler" katmanı: etkinliğin konumu yok → `ProgramOzetDto.tesisSlug` ile tesisin koordinatı. Bitmiş ya da
  /// tesisi koordinatsız etkinlik gösterilmez. Alt satır dilden bağımsız (gün.ay · saat · tesis), durum `kayıtlı/kontenjan`.
  static MapPinsData eventPins(List<Map<String, dynamic>> programs, List<Map<String, dynamic>> facilities, {required DateTime today}) {
    final day = DateTime(today.year, today.month, today.day);
    final places = {for (final f in facilities) if (hasCoordinates(f)) id(f): f};
    final categories = <String, MapCategory>{};
    final perPlace = <String, int>{};
    final pins = <MapPin>[];
    for (final j in programs) {
      final place = places[ContentMappers.str(j['tesisSlug'])];
      final start = ContentMappers.dateTime(j['baslangicTarihi'], j['baslangicSaati']);
      final end = DateTime.tryParse(ContentMappers.str(j['bitisTarihi'])) ?? start;
      if (place == null || start == null || end == null || end.isBefore(day)) continue;
      final catId = ContentMappers.categoryId(j, const {});
      final cat = categories.putIfAbsent(
        catId,
        () => MapCategory(id: catId, label: ContentMappers.str(j['kategoriAdi'], catId), color: _eventColors[categories.length % _eventColors.length]),
      );
      final slot = perPlace.update(id(place), (n) => n + 1, ifAbsent: () => 0);
      final angle = slot * 2.4; // altın açı: komşu iğneler birbirinden uzak düşer
      final r = slot == 0 ? 0.0 : _eventSpread * math.sqrt(slot.toDouble());
      final quota = (j['kontenjan'] as num?)?.toInt() ?? 0, taken = (j['kayitliSayisi'] as num?)?.toInt() ?? 0;
      final full = quota > 0 && ((j['kalanKontenjan'] as num?)?.toInt() ?? (quota - taken)) <= 0;
      String two(int v) => v.toString().padLeft(2, '0');
      pins.add(
        MapPin(
          id: 'evt-${ContentMappers.str(j['id'])}',
          layer: MapLayer.events,
          name: ContentMappers.str(j['ad']),
          lat: (place['enlem'] as num).toDouble() + r * math.cos(angle),
          lng: (place['boylam'] as num).toDouble() + r * math.sin(angle),
          categoryId: catId,
          subtitle: [
            '${two(start.day)}.${two(start.month)} · ${two(start.hour)}:${two(start.minute)}',
            ContentMappers.str(j['tesisAdi'], ContentMappers.str(place['ad'])),
          ].where((s) => s.isNotEmpty).join(' · '),
          status: quota > 0 ? '$taken/$quota' : '',
          statusTone: full ? 'warn' : 'ok',
          color: cat.color,
          tone: _eventTones[categories.keys.toList().indexOf(catId) % _eventTones.length],
          icon: 'calendar',
          targetId: ContentMappers.str(j['id']),
        ),
      );
    }
    return MapPinsData(categories: categories.values.toList(), pins: pins);
  }

  /// Galeri öğesi: `TesisGorselDto {medyaId, alt}` → herkese açık medya adresi (1600 px); eski sunucunun adres
  /// metni de kabul edilir (web `guvenliGorsel` kuralıyla).
  static PlaceGalleryImage? galleryImage(Object? g) {
    if (g is Map) {
      final medyaId = ContentMappers.str(g['medyaId']);
      if (medyaId.isEmpty) return null;
      return PlaceGalleryImage(url: '${LiveEndpoints.mediaUrl(medyaId)}?boy=1600', alt: _nullable(g['alt']));
    }
    final url = g == null ? null : imageUrl('$g');
    return url == null ? null : PlaceGalleryImage(url: url);
  }

  /// Haversine (metre).
  static int distanceMeters(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
    return (2 * r * math.asin(math.sqrt(a))).round();
  }

  static List<String> _branches(Map<String, dynamic> j) => _strings(j['branslar']);

  static List<Map<String, dynamic>> _services(Map<String, dynamic> j) => [
    for (final s in (j['hizmetler'] as List?) ?? const [])
      if (s is Map) s.cast<String, dynamic>(),
  ];

  /// Web'in `guvenliGorsel` kuralı: yalnız `https://` ya da site içi göreli yol (`/…`, `//…` değil). Göreli yol site
  /// adresine tamamlanır (ör. `/api/v1/medya/{id}/icerik`); diğerleri gösterilmez.
  static String? imageUrl(String raw) {
    final v = raw.trim();
    if (v.toLowerCase().startsWith('https://')) return v;
    if (v.startsWith('/') && !v.startsWith('//')) return '${ApiConfig.liveSiteUrl}$v';
    return null;
  }

  static List<String> _strings(Object? v) =>
      [for (final e in (v as List?) ?? const []) ContentMappers.str(e)].where((s) => s.isNotEmpty).toList();

  static String? _nullable(Object? v) {
    final s = ContentMappers.str(v).trim();
    return s.isEmpty ? null : s;
  }
}

/// İçerik modülü → ana sayfa banner'ları.
abstract final class HomeContentMappers {
  /// Banner'a dönüştürülen blok tipleri (`BlokTipi`): SLIDER, DUYURULAR, HABERLER, AKTIF_KURSLAR, ONE_CIKAN_TESISLER, CTA.
  static const bannerBlockTypes = {'SLIDER', 'DUYURULAR', 'HABERLER', 'AKTIF_KURSLAR', 'ONE_CIKAN_TESISLER', 'CTA'};

  /// `SayfaGorunumu.bloklar[]` → [HomeBanner] listesi (blok sırası korunur). `SLIDER` bloğunun slaytları
  /// (`icerik.slaytlar`, sitedeki hero) [slides] ile banner olur; slayt yoksa ya da başka blokta `ogeler` tek tek.
  /// [signedIn]: slayttaki üyelik butonu ("Hemen Üye Ol") yalnız misafire gösterilir.
  static List<HomeBanner> bannersFromPage(Map<String, dynamic> page, {bool signedIn = false}) {
    final out = <HomeBanner>[];
    for (final b in (page['bloklar'] as List?) ?? const []) {
      if (b is! Map) continue;
      final tip = ContentMappers.str(b['tip']).toUpperCase();
      if (!bannerBlockTypes.contains(tip)) continue;
      final fromSlides = tip == 'SLIDER' ? slides(b.cast<String, dynamic>(), signedIn: signedIn) : const <HomeBanner>[];
      if (fromSlides.isNotEmpty) {
        out.addAll(fromSlides);
        continue;
      }
      final kicker = ContentMappers.str(b['baslik']);
      for (final o in (b['ogeler'] as List?) ?? const []) {
        if (o is! Map) continue;
        final j = o.cast<String, dynamic>();
        out.add(tip == 'ONE_CIKAN_TESISLER' ? facility(j) : _banner(j, kicker: kicker, blockType: tip));
      }
    }
    return out;
  }

  /// Sitedeki hero slaytları (`SLIDER.icerik.slaytlar[]`) → [HomeBanner]; sitedeki gibi başlıksız ya da pasif
  /// (`aktif: false`) slayt düşer.
  /// - Üst etiket: kısa sekme adı (`sekme`, ör. "Havuzlar"); yoksa `ustBaslik`. Başlık: `baslik`.
  /// - CTA ve dokunma hedefi: en çok iki butondan ilki ([slideButton]); açılamayan buton atlanır. Üyelik butonu
  ///   misafirde kayda açılır, girişli kişide atlanır (sitede "Hesabım" olur; uygulamada Profil sekmesi zaten var).
  /// - Ton: sahneden (`sahne`: kulüp pembe · havuz turkuaz · spor sarı · BU'AN mor), sahne yoksa `ton` (1–4) sırasıyla.
  static List<HomeBanner> slides(Map<String, dynamic> block, {bool signedIn = false}) {
    final content = block['icerik'];
    final list = content is Map ? content['slaytlar'] : null;
    if (list is! List) return const [];
    final out = <HomeBanner>[];
    for (final s in list) {
      if (s is! Map || s['aktif'] == false) continue;
      final title = ContentMappers.str(s['baslik']).trim();
      if (title.isEmpty) continue;
      final buttons = [
        for (final b in ((s['butonlar'] as List?) ?? const []).take(2))
          if (b is Map) slideButton(b.cast<String, dynamic>(), signedIn: signedIn),
      ].nonNulls;
      final cta = buttons.firstOrNull;
      final tab = ContentMappers.str(s['sekme']).trim();
      out.add(
        HomeBanner(
          id: 'slayt-${out.length + 1}',
          kicker: tab.isNotEmpty ? tab : ContentMappers.str(s['ustBaslik']).trim(),
          title: title,
          ctaLabel: cta?.$1,
          tone: _sceneTones[ContentMappers.str(s['sahne']).toLowerCase()] ??
              _sceneTones.values.elementAt((ContentMappers.int_(s['ton'], 1) - 1).clamp(0, _sceneTones.length - 1)),
          link: cta?.$2 ?? const AppLink(type: 'announcement'),
        ),
      );
    }
    return out;
  }

  /// Slayt sahnesi → banner tonu; sıra sitedeki `ton` 1–4 ile aynı (sahne yoksa ton buradan seçilir).
  static const _sceneTones = {'kulup': 'opportunity', 'havuz': 'event', 'spor': 'spin', 'buan': 'buan'};

  /// Slayt butonu → (etiket, hedef). `hedef {tur, deger}` sitedeki gibi çözülür: LISTE site yolu, SAYFA `/sayfa/…`,
  /// TESIS `/tesisler/…`, DIS `https://` adres; UYELIK misafirde kayıt (girişliyken null). Eski içerikteki düz
  /// `adres` de okunur. Etiketsiz ya da uygulamada açılamayan buton → null.
  static (String, AppLink)? slideButton(Map<String, dynamic> b, {bool signedIn = false}) {
    final label = ContentMappers.str(b['metin']).trim();
    final target = b['hedef'];
    final value = target is Map ? ContentMappers.str(target['deger']).trim() : '';
    final link = switch (target is Map ? ContentMappers.str(target['tur']).toUpperCase() : null) {
      'UYELIK' => signedIn ? null : const AppLink(type: 'register'),
      'LISTE' when value.startsWith('/') && !value.startsWith('//') => _sitePath(value),
      'SAYFA' when _slug.hasMatch(value) => _sitePath('/sayfa/$value'),
      'TESIS' when _slug.hasMatch(value) => _sitePath('/tesisler/$value'),
      'DIS' when value.toLowerCase().startsWith('https://') => linkFor(value),
      null => switch (linkFor(b['adres'] ?? b['href'])) {
        AppLink(type: 'announcement') => null,
        final l => l,
      },
      _ => null,
    };
    return label.isEmpty || link == null ? null : (label, link);
  }

  static final _slug = RegExp(r'^[a-z0-9][a-z0-9-]*$');

  /// Aktif kurslar bloğunun başlığı yoksa banner üst etiketi ve CTA'sı (tasarımdaki etkinlik banner'ı gibi). İçerik
  /// panelden Türkçe geldiğinden etiket de Türkçe (duyurudaki "DUYURU" gibi).
  static const openRegistrationKicker = 'Kayıt açık', reserveCta = 'Yerini ayırt';

  /// Öne çıkan tesis kartının üst etiketi ve CTA'sı (içerik Türkçe geldiğinden Türkçe; etiket kartta büyük harfle).
  static const youthCenterKicker = 'Gençlik Merkezi', facilityKicker = 'Spor Tesisi', facilityCta = 'Tesisi gör';

  /// Öne çıkan tesis (`ONE_CIKAN_TESISLER` öğesi `{id, baslik, ozet: adres, gorsel, baglanti}`) → fotoğraflı banner.
  /// Gençlik merkezi pembe (`opportunity`, sitedeki "kulüp" sahnesi), diğer tesisler sarı (`spin`, "spor" sahnesi).
  /// Adres CTA'ya yazılmaz (sığmayıp okunmaz hâle geliyordu): kartta yalnız ilçesi ([district]) görünür.
  static HomeBanner facility(Map<String, dynamic> j) {
    final name = ContentMappers.str(j['baslik']).trim();
    final youth = trLower(name).contains('gençlik merkez');
    return HomeBanner(
      id: ContentMappers.str(j['id']),
      kicker: youth ? youthCenterKicker : facilityKicker,
      title: name,
      ctaLabel: facilityCta,
      tone: youth ? 'opportunity' : 'spin',
      link: linkFor(j['baglanti']),
      image: _mediaUrl(ContentMappers.str(j['gorsel'])),
      place: district(ContentMappers.str(j['ozet'])),
      icon: facilityIcon(name),
    );
  }

  /// Tesis görseli (`/api/v1/medya/{id}/icerik?boy=800`) → API kökünde tam adres (fırsat görselleri gibi); `https://`
  /// adres olduğu gibi. Başka biçim (`http://`, `//…`) gösterilmez: kart çizimle düşer.
  static String? _mediaUrl(String raw) {
    final v = raw.trim();
    if (v.toLowerCase().startsWith('https://')) return v;
    if (v.startsWith('/') && !v.startsWith('//')) return Uri.parse(ApiConfig.liveBaseUrl).resolve(v).toString();
    return null;
  }

  /// Tesis adından rozet ikonu: gençlik merkezi → bina, okçuluk → hedef, havuz/yüzme → havuz, tenis → tenis, diğerleri → top.
  static String facilityIcon(String name) {
    final n = trLower(name);
    if (n.contains('gençlik merkez')) return 'building';
    if (n.contains('okçuluk')) return 'target';
    if (n.contains('havuz') || n.contains('yüzme')) return 'pool';
    if (n.contains('tenis')) return 'tennis';
    return 'ball';
  }

  static const _districts = [
    'Osmangazi', 'Nilüfer', 'Yıldırım', 'Gemlik', 'İnegöl', 'Mudanya', 'Gürsu', 'Kestel', 'Mustafakemalpaşa',
    'Karacabey', 'Orhangazi', 'İznik', 'Yenişehir', 'Orhaneli', 'Keles', 'Büyükorhan', 'Harmancık',
  ];

  /// Adresteki Bursa ilçesi (`"… 16190 Osmangazi/Bursa"` → Osmangazi); bulunamazsa null. Adreste birden çok ilçe adı
  /// geçerse (ör. "Nilüfer Cd." sokağı) en sondaki alınır: ilçe adresin sonunda yazılır. Panelden gelen adreslerdeki
  /// birleşik üst nokta (U+0307) önce temizlenir.
  static String? district(String address) {
    final a = trLower(address.replaceAll('\u0307', ''));
    String? found;
    var at = -1;
    for (final d in _districts) {
      final i = a.lastIndexOf(trLower(d));
      if (i > at) (at, found) = (i, d);
    }
    return found;
  }

  /// `IcerikOzeti` (duyuru/haber) → [HomeBanner].
  /// Spor dalı (`SporDaliDto {id, ad, slug, ikon}`) → Keşfet kısayolu. Yüzme → havuzlar; diğerleri → spor okulları.
  static HomeShortcut branchShortcut(Map<String, dynamic> j, {int tone = 1}) {
    final slug = '${j['slug'] ?? ''}'.toLowerCase();
    final pool = slug.startsWith('yuz');
    return HomeShortcut(
      id: slug.isEmpty ? '${j['id']}' : slug,
      label: '${j['ad'] ?? ''}',
      icon: pool ? 'pool' : (slug.startsWith('tenis') ? 'tennis' : 'ball'),
      tone: tone,
      link: AppLink(type: pool ? 'pools' : 'sportsSchools'),
    );
  }

  /// `IcerikOzeti` (duyuru) → banner; sitedeki duyuru sayfasına (`/duyurular/{slug}`) açılır.
  static HomeBanner announcement(Map<String, dynamic> j) {
    final slug = ContentMappers.str(j['slug']);
    return _banner({...j, 'baglanti': slug.isEmpty ? null : '/duyurular/$slug'}, kicker: 'DUYURU', blockType: 'DUYURULAR');
  }

  static HomeBanner _banner(Map<String, dynamic> j, {required String kicker, required String blockType}) {
    final id = ContentMappers.str(j['id']);
    final isEvent = blockType == 'AKTIF_KURSLAR';
    return HomeBanner(
      id: id,
      kicker: isEvent && kicker.trim().isEmpty ? openRegistrationKicker : kicker,
      title: ContentMappers.str(j['baslik']),
      // Kurs öğesinde `ozet` programın özetidir (buton yazısı değil) → kayıt CTA'sı.
      ctaLabel: isEvent ? reserveCta : _nullable(j['ozet']),
      tone: isEvent || blockType == 'ONE_CIKAN_TESISLER' ? 'event' : 'buan',
      link: isEvent && id.isNotEmpty ? AppLink(type: 'event', id: id) : linkFor(j['baglanti']),
    );
  }

  /// CMS bağlantısı (`baglanti`) → uygulama hedefi. Site yolları karşılık gelen ekrana açılır; karşılığı olmayan site
  /// sayfası (duyuru, haber, sayfa…) ve dış `https://` adres tarayıcıda (`web`). Bağlantı yoksa dokunulunca açılmaz.
  static AppLink linkFor(Object? baglanti) {
    final raw = ContentMappers.str(baglanti).trim();
    if (raw.startsWith('/') && !raw.startsWith('//')) return _sitePath(raw);
    final uri = raw.toLowerCase().startsWith('https://') ? Uri.tryParse(raw) : null;
    if (uri == null) return const AppLink(type: 'announcement');
    return uri.host == Uri.parse(ApiConfig.liveSiteUrl).host
        ? _sitePath(uri.fragment.isEmpty ? uri.path : '${uri.path}#${uri.fragment}')
        : AppLink(type: 'web', id: raw);
  }

  static AppLink _sitePath(String path) {
    final uri = Uri.parse(path);
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final head = segments.firstOrNull;
    final second = segments.length > 1 ? segments[1] : null;
    final third = segments.length > 2 ? segments[2] : null;
    return switch (head) {
      null => const AppLink(type: 'announcement'),
      'programlar' when second != null => AppLink(type: 'event', id: second),
      'etkinlikler' => const AppLink(type: 'events'),
      'tesisler' when second != null => AppLink(type: 'place', id: second),
      'tesisler' => const AppLink(type: 'map'),
      // Yüzme programı `/havuzlar/{tesis}/{programId}`: seans ekranı.
      'havuzlar' when third != null => AppLink(type: 'sessions', id: third),
      'havuzlar' => const AppLink(type: 'pools'),
      // CMS içeriği uygulama içi içerik sayfasında (`icerik/sayfa/{slug}`); liste sayfaları haber/duyuru listesinde.
      'haberler' || 'duyurular' || 'sayfa' when second != null => AppLink(type: 'content', id: second),
      'haberler' => const AppLink(type: 'news'),
      'duyurular' => const AppLink(type: 'announcements'),
      // `/sss#soru-{id}`: SSS ekranında o soru açık.
      'sss' => AppLink(type: 'faq', id: uri.fragment.startsWith('soru-') ? uri.fragment.substring(5) : null),
      'spor-okullari' || 'tenis' => const AppLink(type: 'sportsSchools'),
      'firsatlar' => const AppLink(type: 'opportunities'),
      'buan' => const AppLink(type: 'buan'),
      'hesabim' when second == 'kart' => const AppLink(type: 'card'),
      'hesabim' when second == 'basvurular' => const AppLink(type: 'applications'),
      'hesabim' => const AppLink(type: 'profile'),
      // Sitenin giriş/kayıt sayfası Bursa Hesabı'na yönlendirir: uygulamada kendi giriş/üyelik akışı açılır.
      'giris' => const AppLink(type: 'login'),
      'kayit' => const AppLink(type: 'register'),
      _ => AppLink(type: 'web', id: '${ApiConfig.liveSiteUrl}$path'),
    };
  }

  static String? _nullable(Object? v) {
    final s = ContentMappers.str(v).trim();
    return s.isEmpty ? null : s;
  }
}
