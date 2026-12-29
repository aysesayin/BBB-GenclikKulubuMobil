import '../../../../core/content/slider_paths.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/utils/formatters.dart';
import '../../../models/events/event_detail.dart';
import '../../../models/events/event_item.dart';
import '../../../models/home/home_items.dart';
import '../../../models/services/session.dart' show Gender;
import 'cart_mappers.dart';
import 'registration_mappers.dart';
import 'services_mappers.dart';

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

  /// Program etkinlik mi? `kategoriTipi` geldiyse ona bakılır; gelmediyse (eski sunucu) `tip=ETKINLIK`
  /// sorgusuna güvenilir → true.
  static bool isEventProgram(Map<String, dynamic> j) {
    final t = str(j['kategoriTipi']).toUpperCase();
    return t.isEmpty || t == eventCategoryType;
  }

  /// Program seans seçilerek mi satılıyor (`kayitModeli: SEANS`, ör. kort kiralama, havuz günlük giriş)? Tarih ve
  /// saat seans ekranında seçilir; seçimsiz başvuruyu sunucu `seans.gerekli` ile reddeder.
  static bool sessionSale(Map<String, dynamic> j) => str(j['kayitModeli']).toUpperCase() == 'SEANS';

  /// `GET programlar/slug/{slug}` yanıtı `{guncelSlug, redirectMi, detay: ProgramDetayDto}`; düz `ProgramDetayDto`
  /// dönen eski sunucu da okunur.
  static Map<String, dynamic> programBySlug(Map<String, dynamic> j) =>
      j['detay'] is Map ? (j['detay'] as Map).cast<String, dynamic>() : j;

  static EventCategory category(Map<String, dynamic> j) => EventCategory(id: str(j['id']), label: str(j['ad']));

  /// Kategori kimliği: `kategoriId` geldiyse o; yoksa `kategoriAdi` üzerinden kategori listesinden, o da yoksa kod/ad.
  static String categoryId(Map<String, dynamic> program, Map<String, String> idsByName) {
    final id = str(program['kategoriId']);
    if (id.isNotEmpty) return id;
    final name = str(program['kategoriAdi']);
    return idsByName[name] ?? str(program['kategoriKodu'], name);
  }

  /// `basvuruDurumu` → [EventDetail.applicationStatus] (`none | applied | waitlisted`).
  static String applicationStatus(Object? basvuruDurumu) => switch (str(basvuruDurumu).toUpperCase()) {
    'SEPETTE' || 'BEKLEMEDE' || 'ONAYLANDI' => 'applied',
    'BEKLEME_LISTESI' => 'waitlisted',
    _ => 'none',
  };

  /// İkon: kategori adından; sezgi "calendar"da kalırsa `sporDaliSlug` denenir.
  static String iconForProgram(Map<String, dynamic> j, String categoryLabel) {
    final byName = iconFor(categoryLabel);
    return byName != 'calendar' ? byName : iconFor(str(j['sporDaliSlug']));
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
      icon: iconForProgram(j, catLabel),
      tone: toneKey(catId),
      coverUrl: coverUrl(j),
      sport: str(j['sporDaliSlug']),
      // Özet DTO'da bayrak yok; dolu + bekleyen varsa bekleme listesi açık sayılır.
      waitlistOpen: j['beklemeListesiAcikMi'] == true || (int_(j['kalanKontenjan']) <= 0 && int_(j['beklemeSayisi']) > 0),
      // "Ücretsiz" etiketiyle aynı kural: bayrak yoksa ücretsiz sayılır.
      isFree: j['ucretliMi'] != true,
      checkInBuan: _reward(j),
      registration: RegistrationMappers.status(j),
    );
  }

  static List<String> _tags(Map<String, dynamic> j) => [
    if (j['ucretliMi'] != true) 'Ücretsiz',
    // `doluluk` gelirse kart rozeti kayıt durumundan çizilir (`registrationBadge`).
    if (j['doluluk'] == null && int_(j['kalanKontenjan']) <= 0 && int_(j['kontenjan']) > 0) 'DOLU',
  ];

  static int? _reward(Map<String, dynamic> j) {
    final p = int_(j['odulPuani']);
    return p > 0 ? p : null;
  }

  static HomeEvent homeEvent(Map<String, dynamic> j) {
    final catId = categoryId(j, const {});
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

  /// `ProgramDetayDto` → [EventDetail]. Katılımcı avatarları ve kota metni canlıda yok → varsayılanlar;
  /// başvuru durumu `basvuruDurumu` (eski sunucuda yok → `none`).
  static EventDetail eventDetail(Map<String, dynamic> j, {Map<String, String> categoryIds = const {}}) {
    final catId = categoryId(j, categoryIds);
    final catLabel = str(j['kategoriAdi']);
    final uygunluk = j['uygunluk'] is Map ? (j['uygunluk'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final icerik = j['icerik'] is Map ? (j['icerik'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final paid = j['ucretliMi'] == true;
    final reward = _reward(j);
    final lessons = ProgramApplicationMappers.lessonDates(j);
    return EventDetail(
      id: str(j['id']),
      sitePath: SliderPaths.program(
        slug: str(j['seo'] is Map ? (j['seo'] as Map)['slug'] : null).trim(),
        id: str(j['id']),
        sport: str(j['sporDaliSlug']),
        facilitySlug: str(j['tesisSlug']),
        sportsSchool: j['sporOkuluMu'] == true,
      ),
      title: str(j['ad']),
      categoryId: catId,
      categoryLabel: catLabel,
      // Tarih yoksa bugün (saatsiz: gün sonuna kadar sürer sayılır, hemen "bitti" görünmez).
      startsAt: dateTime(j['baslangicTarihi'], j['baslangicSaati']) ?? _today(),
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
      icon: iconForProgram(j, catLabel),
      tone: toneKey(catId),
      waitlistOpen: j['beklemeListesiAcikMi'] == true,
      applicationStatus: _detailStatus(j),
      coverUrl: coverUrl(j),
      registration: RegistrationMappers.status(j),
      seriesId: _nullable(j['seriId']),
      sessionSale: sessionSale(j),
      saleHorizonDays: j['satisUfkuGun'] is num ? int_(j['satisUfkuGun']) : null,
      termGroup: str(j['ustDonemAdi']).trim(),
      sport: str(j['sporDaliSlug']),
      days: [for (final d in (j['dersGunleri'] as List?) ?? const []) if (d is num) d.toInt()],
      lessonCount: int_(j['dersSayisi']),
      sessionPattern: [
        for (final s in (j['seansDuzeni'] as List?) ?? const [])
          if (s is Map)
            SessionPattern(
              days: [for (final d in (s['gunler'] as List?) ?? const []) if (d is num) d.toInt()],
              start: _hhmm(s['baslangicSaati']),
              end: _hhmm(s['bitisSaati']),
              gender: switch (SessionMappers.gender(s['cinsiyet'] as String?)) {
                Gender.male => Gender.male,
                Gender.female => Gender.female,
                _ => Gender.mixed,
              },
            ),
      ],
      groups: [
        for (final g in (j['gruplar'] as List?) ?? const [])
          if (g is Map)
            ProgramApplicationMappers.group(
              g.cast<String, dynamic>(),
              programLessons: lessons,
              programGender: ProgramApplicationMappers.programGender(j),
            ),
      ],
    );
  }

  /// `TimeOnly` ("08:00:00") → "08:00".
  static String _hhmm(Object? v) {
    final s = v is String ? v.trim() : '';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  /// DTO'da son başvuru tarihi yok; başvurulmamışken `kayitAlinabilirMi == false` → `closed` (CTA kapalı, uydurma
  /// "son başvuru" tarihi gösterilmez). Bayrak yoksa (eski sunucu) açık sayılır.
  static String _detailStatus(Map<String, dynamic> j) {
    final s = applicationStatus(j['basvuruDurumu']);
    return s == 'none' && j['kayitAlinabilirMi'] == false ? 'closed' : s;
  }

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Kapak: `kapakMedyaId`, yoksa vitrindeki ilk kullanılabilir görsel (`medya[]`, YOUTUBE hariç). Web ile aynı adres.
  static String? coverUrl(Map<String, dynamic> j) {
    final cover = _nullable(j['kapakMedyaId']);
    if (cover != null) return LiveEndpoints.mediaUrl(cover);
    for (final m in (j['medya'] as List?) ?? const []) {
      if (m is! Map || m['kullanilabilirMi'] == false || str(m['tip']).toUpperCase() == 'YOUTUBE') continue;
      final id = _nullable(m['medyaId']);
      if (id != null) return LiveEndpoints.mediaUrl(id);
    }
    return null;
  }

  static String? _nullable(Object? v) {
    final s = str(v).trim();
    return s.isEmpty ? null : s;
  }

  // ---- Program → arama ---------------------------------------------------

  /// Arama karşılaştırması için Türkçe küçük harf + kırpma.
  static String fold(String s) => trLower(s).trim();

  /// Program [from]–[to] aralığına değiyor mu (tarih bazlı, saat yok sayılır)?
  static bool overlaps(Map<String, dynamic> j, DateTime from, DateTime to) {
    final s = dateTime(j['baslangicTarihi'], null);
    final e = dateTime(j['bitisTarihi'], null) ?? s;
    if (s == null || e == null) return true;
    final f = DateTime(from.year, from.month, from.day), t = DateTime(to.year, to.month, to.day);
    return !e.isBefore(f) && !s.isAfter(t);
  }
}
