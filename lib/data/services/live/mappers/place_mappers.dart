import 'dart:math' as math;

import '../../../../core/network/api_endpoints.dart';
import '../../../models/home/app_link.dart';
import '../../../models/home/home_feed.dart';
import '../../../models/home/home_items.dart';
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
    categoryLabel: _branches(j).join(' · '),
    tone: 'tile5',
    icon: 'sport',
    distanceMeters: distanceMeters,
  );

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
      gallery: [for (final g in _strings(j['gorseller'])) if (imageUrl(g) case final url?) PlaceGalleryImage(url: url)],
      amenities: [for (final s in services) ContentMappers.str(s['ad'])],
      // TODO(varsayım): canlı API'de check-in / BUAN yok → alt CTA kapalı.
      checkInEnabled: false,
    );
  }

  static SearchResult searchResult(Map<String, dynamic> j) => SearchResult(
    id: id(j),
    type: SearchResultType.place,
    title: ContentMappers.str(j['ad']),
    subtitle: [if (ContentMappers.str(j['adres']).isNotEmpty) ContentMappers.str(j['adres']), ..._branches(j)].join(' · '),
  );

  /// "Yakınındaki Yerler" özeti: ilk tesis + kalan sayısı. Mesafe bilinmiyor → 0.
  static HomeNearby? nearby(List<Map<String, dynamic>> facilities) {
    if (facilities.isEmpty) return null;
    final first = facilities.first;
    return HomeNearby(placeId: id(first), label: ContentMappers.str(first['ad']), moreCount: facilities.length - 1);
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
  /// Banner'a dönüştürülen blok tipleri (`BlokTipi`): SLIDER, DUYURULAR, HABERLER, AKTIF_KURSLAR, CTA.
  static const bannerBlockTypes = {'SLIDER', 'DUYURULAR', 'HABERLER', 'AKTIF_KURSLAR', 'CTA'};

  /// `SayfaGorunumu.bloklar[].ogeler[]` → [HomeBanner] listesi (blok sırası korunur).
  static List<HomeBanner> bannersFromPage(Map<String, dynamic> page) {
    final out = <HomeBanner>[];
    for (final b in (page['bloklar'] as List?) ?? const []) {
      if (b is! Map) continue;
      final tip = ContentMappers.str(b['tip']).toUpperCase();
      if (!bannerBlockTypes.contains(tip)) continue;
      final kicker = ContentMappers.str(b['baslik']);
      for (final o in (b['ogeler'] as List?) ?? const []) {
        if (o is Map) out.add(_banner(o.cast<String, dynamic>(), kicker: kicker, blockType: tip));
      }
    }
    return out;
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

  static HomeBanner announcement(Map<String, dynamic> j) => _banner(j, kicker: 'DUYURU', blockType: 'DUYURULAR');

  static HomeBanner _banner(Map<String, dynamic> j, {required String kicker, required String blockType}) {
    final isEvent = blockType == 'AKTIF_KURSLAR';
    return HomeBanner(
      id: ContentMappers.str(j['id']),
      kicker: kicker,
      title: ContentMappers.str(j['baslik']),
      ctaLabel: _nullable(j['ozet']),
      tone: isEvent ? 'event' : 'buan',
      // TODO(varsayım): CMS sayfası / dış bağlantı için mobil rota yok → `announcement` bilinmeyen tür, dokununca açılmaz.
      link: isEvent ? AppLink(type: 'event', id: ContentMappers.str(j['id'])) : const AppLink(type: 'announcement'),
    );
  }

  static String? _nullable(Object? v) {
    final s = ContentMappers.str(v).trim();
    return s.isEmpty ? null : s;
  }
}
