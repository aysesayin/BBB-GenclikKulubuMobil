import '../../../core/utils/formatters.dart';
import '../../../core/widgets/category_art.dart';
import '../../../data/models/map/map_pin.dart';

/// Haritadaki her iğnenin, kategori çipinin ve listedeki yerin renkli çizimi ([CategoryArt] anahtarı).
///
/// - **Yerler:** canlıda iğne çizimi veriden gelir (`PlaceMappers.facilityArt`: bina, gençlik ve spor, havuz …);
///   örnek verideki eski anahtarlarda (youth, sport) adından ayrıntı (okçuluk → hedef, havuz → can simidi …).
/// - **Etkinlikler:** önce adı, sonra kategorisi (Konser → nota, Doğa Yürüyüşü → dağ, Kariyer Atölyesi → ampul …);
///   tanınmazsa takvim.
/// - **Fırsatlar:** sunucu kategorisi (`ULASIM` → otobüs …), yoksa adı; tanınmazsa indirim etiketi.
abstract final class MapArt {
  static String ofPin(MapPin pin, {String? categoryLabel}) => switch (pin.layer) {
    MapLayer.places => place(pin.icon, pin.name),
    MapLayer.events => _match(pin.name) ?? _match(categoryLabel ?? '') ?? 'calendar',
    MapLayer.opportunities => _opportunity[pin.categoryId] ?? _match(pin.name) ?? _match(categoryLabel ?? '') ?? 'tag',
  };

  /// Yer listesindeki ve önizlemedeki tesis: tesis türü anahtarı (`MapPin.icon` / `NearbyPlace.icon`) ve adı.
  static String place(String icon, String name) => switch (icon) {
    'youth' => _sport(name) ?? (trLower(name).contains('spor') ? 'complex' : 'building'),
    'sport' => _sport(name) ?? 'ball',
    final k when k != 'pin' && CategoryArt.svgs.containsKey(k) => k,
    _ => _match(name) ?? 'pin',
  };

  /// Kategori çipi: katmanın ve kategorinin adına göre (yer kategorilerinde kimlik sitedeki kısa addır: `spor`,
  /// `genclik`; branş çiplerinde `brans-yuzme` …).
  static String ofCategory(MapLayer layer, MapCategory c) => switch (layer) {
    MapLayer.places => _match('${c.id} ${c.label}') ?? (trLower('${c.id} ${c.label}').contains('gençlik') ? 'building' : 'pin'),
    MapLayer.events => _match(c.label) ?? 'calendar',
    MapLayer.opportunities => _opportunity[c.id] ?? _match(c.label) ?? 'tag',
  };

  /// Branşı adından belli tesis (okçuluk, havuz, tenis, kamp); genel spor adı sayılmaz.
  static String? _sport(String name) => switch (_match(name)) {
    final k? when const {'target', 'pool', 'tennis', 'camp'}.contains(k) => k,
    _ => null,
  };

  /// Sitedeki fırsat kategorileri (`OpportunityMappers` ile aynı enum adları).
  static const _opportunity = <String, String>{
    'ULASIM': 'bus',
    'EGLENCE': 'game',
    'YEMEK': 'food',
    'KITAP': 'book',
    'EGITIM': 'cap',
    'SPOR': 'ball',
    'TEKNOLOJI': 'phone',
    'GUZELLIK': 'sparkle',
    'SAGLIK': 'health',
    'ALISVERIS': 'bag',
    'TURIZM': 'globe',
  };

  /// Sırası önemli: önce ayrıntılı türler (okçuluk, havuz …), sonra genel olanlar (spor, eğitim).
  static const _rules = <(List<String>, String)>[
    (['okçuluk', 'okculuk'], 'target'),
    (['havuz', 'yüzme', 'yuzme'], 'pool'),
    (['tenis'], 'tennis'),
    (['gençlik merkez', 'genclik-merkez', 'gençlik nokta'], 'building'),
    (['tiyatro', 'sahne', 'prova', 'opera', 'gösteri'], 'theatre'),
    (['konser', 'müzik', 'festival', 'koro'], 'music'),
    (['fotoğraf', 'sergi', 'galeri', 'sanat', 'resim'], 'gallery'),
    (['doğa', 'yürüyüş', 'trekking', 'orman', 'bisiklet'], 'nature'),
    (['robot', 'arduino', 'kodlama', 'yazılım', 'bilim', 'bilişim'], 'science'),
    (['kariyer', 'atölye', 'mülakat', 'girişim'], 'idea'),
    (['kamp'], 'camp'),
    (['kitap', 'kırtasiye', 'kütüphane'], 'book'),
    (['kafe', 'cafe', 'yemek', 'restoran', 'kahve', 'pizza', 'burger', 'tatlı'], 'food'),
    (['teleferik', 'burulaş', 'ulaşım', 'otobüs', 'metro'], 'bus'),
    (['eğlence', 'extrem', 'oyun', 'sinema', 'lunapark', 'bowling'], 'game'),
    (['kuaför', 'güzellik', 'kozmetik'], 'sparkle'),
    (['sağlık', 'eczane', 'klinik'], 'health'),
    (['alışveriş', 'mağaza', 'giyim'], 'bag'),
    (['turizm', 'seyahat', 'otel', 'gezi'], 'globe'),
    (['teknoloji', 'telefon', 'elektronik'], 'phone'),
    (['kurs', 'eğitim', 'seminer', 'okul', 'ders'], 'cap'),
    (['spor', 'zumba', 'futbol', 'basketbol', 'voleybol', 'koşu', 'maraton', 'turnuva', 'fitness', 'stadyum'], 'ball'),
    (['müze', 'kültür', 'kultur', 'tarih', 'miras'], 'museum'),
    (['sosyal', 'buluşma', 'gönüllü'], 'social'),
  ];

  static String? _match(String text) {
    final t = trLower(text);
    if (t.trim().isEmpty) return null;
    for (final (words, kind) in _rules) {
      if (words.any(t.contains)) return kind;
    }
    return null;
  }
}
