import '../../../models/catalog/catalog.dart';
import '../../../models/map/map_pin.dart';
import 'content_mappers.dart';
import 'place_mappers.dart';

/// Katalog uçları (tesis hizmetleri, tesis kategorileri, program dersleri, eğitmen, genel takvim) → model.
/// Kaynak: `TesisDto.cs` (TesisHizmetiDto, TesisKategorisiDto), `ProgramDto.cs` (DersDto), `TakvimDto.cs`,
/// `EgitmenController.cs` (PublicEgitmenDto).
abstract final class CatalogMappers {
  static final _guid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  static bool isGuid(String s) => _guid.hasMatch(s);

  static PlaceOffering offering(Map<String, dynamic> j) {
    final path = _nullable(j['siteYolu']);
    return PlaceOffering(
      id: ContentMappers.str(j['id']),
      name: ContentMappers.str(j['ad']),
      branchName: _nullable(j['sporDaliAdi']),
      description: _nullable(j['aciklama']),
      link: path == null ? null : HomeContentMappers.linkFor(path),
    );
  }

  /// `tesis-kategorileri` → (slug, ad) panel sırasıyla (`siraNo`); pasifler atılır.
  static List<(String, String)> facilityCategories(List<Map<String, dynamic>> rows) {
    final active = [
      for (final r in rows)
        if (r['aktifMi'] != false && ContentMappers.str(r['slug']).isNotEmpty) r,
    ]..sort((a, b) => ContentMappers.int_(a['siraNo']).compareTo(ContentMappers.int_(b['siraNo'])));
    return [for (final r in active) (ContentMappers.str(r['slug']), ContentMappers.str(r['ad']))];
  }

  /// Harita "Yerler" çipleri: panelin kategori sırası ve (çevrilmiş) adı. Panel listesinde olmayan çip sonda, eski
  /// sırasıyla kalır; panel listesi boşsa çipler değişmez.
  static List<MapCategory> orderChips(List<MapCategory> chips, List<(String, String)> panel) {
    if (panel.isEmpty) return chips;
    final rank = {for (var i = 0; i < panel.length; i++) panel[i].$1: i};
    final names = {for (final (slug, ad) in panel) slug: ad};
    final sorted = [...chips]..sort((a, b) {
      final c = (rank[a.id] ?? panel.length).compareTo(rank[b.id] ?? panel.length);
      return c != 0 ? c : chips.indexOf(a).compareTo(chips.indexOf(b));
    });
    return [
      for (final c in sorted)
        if ((names[c.id] ?? '').isNotEmpty) c.copyWith(label: names[c.id]!) else c,
    ];
  }

  static LessonStatus lessonStatus(Object? v) => switch (ContentMappers.str(v).toUpperCase()) {
    'PLANLI' || '0' => LessonStatus.planned,
    'DEVAM_EDIYOR' || '1' => LessonStatus.ongoing,
    'TAMAMLANDI' || '2' => LessonStatus.completed,
    'IPTAL' || '3' => LessonStatus.cancelled,
    _ => LessonStatus.unknown,
  };

  /// Tarihi ya da saati okunamayan ders atılır (null).
  static ProgramLesson? lesson(Map<String, dynamic> j) {
    final start = ContentMappers.dateTime(j['tarih'], j['baslangicSaati']);
    final end = ContentMappers.dateTime(j['tarih'], j['bitisSaati']);
    if (start == null) return null;
    return ProgramLesson(
      id: ContentMappers.str(j['id']),
      startsAt: start,
      endsAt: end ?? start,
      status: lessonStatus(j['durum']),
      trainerId: _nullable(j['egitmenId']),
      note: _nullable(j['notlar']),
    );
  }

  /// Dersler başlangıca göre sıralı.
  static List<ProgramLesson> lessons(List<Map<String, dynamic>> rows) =>
      [for (final r in rows) ?lesson(r)]..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  static TrainerProfile trainer(Map<String, dynamic> j) {
    final avatar = _nullable(j['avatarUrl']);
    return TrainerProfile(
      id: ContentMappers.str(j['id']),
      title: _nullable(j['unvan']),
      bio: _nullable(j['biyografi']),
      avatarUrl: avatar == null ? null : PlaceMappers.imageUrl(avatar),
      expertise: _nullable(j['uzmanlik']),
      rating: ContentMappers.num_(j['ortPuan']).toDouble(),
    );
  }

  /// [eventProgramIds]: aynı pencerenin `tip=ETKINLIK` yanıtındaki program kimlikleri (etkinlik detayına gider).
  static List<CalendarDay> calendar(List<Map<String, dynamic>> days, {Set<String> eventProgramIds = const {}}) => [
    for (final d in days)
      if (DateTime.tryParse(ContentMappers.str(d['tarih'])) case final date?)
        CalendarDay(
          date: DateTime(date.year, date.month, date.day),
          specialDayType: _nullable(d['ozelGunTipi']),
          specialDayNote: _nullable(d['ozelGunAciklamasi']),
          sessions: [
            for (final s in (d['seanslar'] as List?) ?? const [])
              if (s is Map) ?session(s.cast<String, dynamic>(), day: d['tarih'], eventProgramIds: eventProgramIds),
          ]..sort((a, b) => a.startsAt.compareTo(b.startsAt)),
        ),
  ]..sort((a, b) => a.date.compareTo(b.date));

  static CalendarSession? session(Map<String, dynamic> s, {required Object? day, Set<String> eventProgramIds = const {}}) {
    final start = ContentMappers.dateTime(day, s['baslangicSaati']);
    if (start == null) return null;
    final programId = ContentMappers.str(s['programId']);
    final category = _nullable(s['kategoriAdi']);
    return CalendarSession(
      id: ContentMappers.str(s['id']),
      programId: programId,
      programName: ContentMappers.str(s['programAdi']),
      startsAt: start,
      endsAt: ContentMappers.dateTime(day, s['bitisSaati']) ?? start,
      categoryName: category,
      tone: ContentMappers.toneKey(category ?? programId),
      capacity: ContentMappers.int_(s['kontenjan']),
      remaining: ContentMappers.int_(s['kalanKontenjan']),
      price: ContentMappers.num_(s['ucret']),
      status: ContentMappers.str(s['durum']).toUpperCase(),
      sellable: s['satilabilirMi'] == true,
      waitlistOpen: s['yedekAcik'] == true,
      isEvent: eventProgramIds.contains(programId),
    );
  }

  /// Takvim yanıtındaki program kimlikleri.
  static Set<String> programIds(List<Map<String, dynamic>> days) => {
    for (final d in days)
      for (final s in (d['seanslar'] as List?) ?? const [])
        if (s is Map && ContentMappers.str(s['programId']).isNotEmpty) ContentMappers.str(s['programId']),
  };

  static String? _nullable(Object? v) {
    final s = ContentMappers.str(v).trim();
    return s.isEmpty ? null : s;
  }
}
