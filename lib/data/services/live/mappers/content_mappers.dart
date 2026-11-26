import '../../../models/events/event_detail.dart';
import '../../../models/events/event_item.dart';
import '../../../models/home/home_items.dart';
import '../../../models/search/search_result.dart';

/// Canlı Kayıt modülü DTO'ları (`ProgramOzetDto`, `ProgramDetayDto`, `KategoriDto`)
/// → mobil etkinlik modelleri. Canlıda "etkinlik" = kategorisi `tip == ETKINLIK` olan program.
/// Eksik alanlar modeldeki `@Default` ile kalır; modele alan eklenmez.
abstract final class ContentMappers {
  /// Canlı kategori tipi: etkinlik programları.
  static const eventCategoryType = 'ETKINLIK';

  // ---- Ortak yardımcılar -------------------------------------------------

  static String str(Object? v, [String fallback = '']) => v == null ? fallback : v.toString();
  static int int_(Object? v, [int fallback = 0]) => v is num ? v.toInt() : int.tryParse('$v') ?? fallback;
  static num num_(Object? v, [num fallback = 0]) => v is num ? v : num.tryParse('$v') ?? fallback;
  static double? dbl(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');

  /// `DateOnly` ("2026-10-17") + `TimeOnly` ("10:00:00") → yerel [DateTime]. Tarih yoksa null.
  static DateTime? dateTime(Object? date, Object? time) {
    final d = str(date);
    if (d.isEmpty) return null;
    final t = str(time);
    return DateTime.tryParse(t.isEmpty ? d : '${d.substring(0, d.length.clamp(0, 10))}T$t');
  }

  /// `tile1…tile6` karo tonu: kategori kimliğinden kararlı seçim.
  static int toneIndex(String seed) => seed.isEmpty ? 4 : (seed.codeUnits.fold<int>(0, (a, c) => a + c) % 6) + 1;
  static String toneKey(String seed) => 'tile${toneIndex(seed)}';

  /// Kategori adından ikon anahtarı (bkz. `HomeIcons.of`).
  static String iconFor(String category) {
    final c = category.toLowerCase();
    if (c.contains('yürüyüş') || c.contains('doğa')) return 'mountain';
    if (c.contains('kamp')) return 'tent';
    if (c.contains('kariyer')) return 'briefcase';
    if (c.contains('teknik') || c.contains('robot') || c.contains('kod')) return 'chip';
    if (c.contains('zumba') || c.contains('müzik') || c.contains('konser')) return 'music';
    if (c.contains('oryantiring')) return 'compass';
    if (c.contains('gezi')) return 'bus';
    if (c.contains('bilim')) return 'sparkle';
    return 'calendar';
  }

  // ---- Kategori ----------------------------------------------------------

  static bool isEventCategory(Map<String, dynamic> j) => str(j['tip']).toUpperCase() == eventCategoryType;

  static EventCategory category(Map<String, dynamic> j) => EventCategory(id: str(j['id']), label: str(j['ad']));

  /// Program özetinde yalnız `kategoriAdi` var; kimliği ad üzerinden kategori listesinden bulunur.
  static String categoryId(Map<String, dynamic> program, Map<String, String> idsByName) {
    final name = str(program['kategoriAdi']);
    return idsByName[name] ?? str(program['kategoriKodu'], name);
  }

  // ---- Program → etkinlik ------------------------------------------------

  static EventItem eventItem(Map<String, dynamic> j, {Map<String, String> categoryIds = const {}}) {
    final catId = categoryId(j, categoryIds);
    final catLabel = str(j['kategoriAdi']);
    final starts = dateTime(j['baslangicTarihi'], j['baslangicSaati']) ?? DateTime.now();
    return EventItem(
      id: str(j['id']),
      title: str(j['ad']),
      categoryId: catId,
      categoryLabel: catLabel,
      startsAt: starts,
      endsAt: dateTime(j['bitisTarihi'], j['bitisSaati']),
      placeName: str(j['tesisAdi']),
      capacity: int_(j['kontenjan']),
      attendeeCount: int_(j['kayitliSayisi']),
      tags: _tags(j),
      icon: iconFor(catLabel),
      tone: toneKey(catId),
      // Özet DTO'da bayrak yok; dolu + bekleyen varsa bekleme listesi açık sayılır.
      waitlistOpen: j['beklemeListesiAcikMi'] == true || (int_(j['kalanKontenjan']) <= 0 && int_(j['beklemeSayisi']) > 0),
      checkInBuan: _reward(j),
    );
  }

  static List<String> _tags(Map<String, dynamic> j) => [
    if (j['ucretliMi'] != true) 'Ücretsiz',
    if (int_(j['kalanKontenjan']) <= 0 && int_(j['kontenjan']) > 0) 'DOLU',
  ];

  static int? _reward(Map<String, dynamic> j) {
    final p = int_(j['odulPuani']);
    return p > 0 ? p : null;
  }

  static HomeEvent homeEvent(Map<String, dynamic> j) {
    final catId = str(j['kategoriKodu'], str(j['kategoriAdi']));
    return HomeEvent(
      id: str(j['id']),
      title: str(j['ad']),
      startsAt: dateTime(j['baslangicTarihi'], j['baslangicSaati']) ?? DateTime.now(),
      place: str(j['tesisAdi']),
      capacity: int_(j['kontenjan']),
      filled: int_(j['kayitliSayisi']),
      tone: toneIndex(catId),
    );
  }

  /// `ProgramDetayDto` → [EventDetail]. Katılımcı avatarları, kota metni ve
  /// başvuru durumu canlıda bu uçta yok → varsayılanlar.
  static EventDetail eventDetail(Map<String, dynamic> j, {Map<String, String> categoryIds = const {}}) {
    final catId = categoryId(j, categoryIds);
    final catLabel = str(j['kategoriAdi']);
    final uygunluk = j['uygunluk'] is Map ? (j['uygunluk'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final icerik = j['icerik'] is Map ? (j['icerik'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final paid = j['ucretliMi'] == true;
    final reward = _reward(j);
    return EventDetail(
      id: str(j['id']),
      title: str(j['ad']),
      categoryId: catId,
      categoryLabel: catLabel,
      startsAt: dateTime(j['baslangicTarihi'], j['baslangicSaati']) ?? DateTime.now(),
      endsAt: dateTime(j['bitisTarihi'], j['bitisSaati']),
      placeName: str(j['tesisAdi']),
      placeNote: _nullable(icerik['bulusmaNoktasi']),
      placeId: _nullable(j['tesisSlug']),
      price: paid ? num_(j['ucret']) : 0,
      priceNote: paid && num_(j['depozitoTutari']) > 0 ? 'Depozito: ${num_(j['depozitoTutari'])}' : null,
      ageMin: uygunluk['minYas'] is num ? int_(uygunluk['minYas']) : null,
      ageMax: uygunluk['maksYas'] is num ? int_(uygunluk['maksYas']) : null,
      capacity: int_(j['kontenjan']),
      attendeeCount: int_(j['kayitliSayisi']),
      checkInBuan: reward,
      program: _nullable(icerik['ozet']) ?? _nullable(icerik['bilgiNotu']) ?? str(j['aciklama']),
      icon: iconFor(catLabel),
      tone: toneKey(catId),
      waitlistOpen: j['beklemeListesiAcikMi'] == true,
      // TODO(varsayım): applicationStatus `kayitlarim` (başka alan) ile birleştirilmedi → 'none'.
    );
  }

  static String? _nullable(Object? v) {
    final s = str(v).trim();
    return s.isEmpty ? null : s;
  }

  // ---- Program → arama ---------------------------------------------------

  static SearchResult programSearchResult(Map<String, dynamic> j) {
    final starts = dateTime(j['baslangicTarihi'], j['baslangicSaati']);
    final parts = [
      if (starts != null) '${starts.day}.${starts.month.toString().padLeft(2, '0')}',
      if (str(j['tesisAdi']).isNotEmpty) str(j['tesisAdi']),
      if (j['ucretliMi'] != true) 'Ücretsiz',
    ];
    return SearchResult(id: str(j['id']), type: SearchResultType.event, title: str(j['ad']), subtitle: parts.join(' · '));
  }

  /// Program [from]–[to] aralığına değiyor mu (tarih bazlı, saat yok sayılır)?
  static bool overlaps(Map<String, dynamic> j, DateTime from, DateTime to) {
    final s = dateTime(j['baslangicTarihi'], null);
    final e = dateTime(j['bitisTarihi'], null) ?? s;
    if (s == null || e == null) return true;
    final f = DateTime(from.year, from.month, from.day), t = DateTime(to.year, to.month, to.day);
    return !e.isBefore(f) && !s.isAfter(t);
  }
}
