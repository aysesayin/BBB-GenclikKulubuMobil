part of '../live_story_service.dart';

/// "Dersin" halkasının kaynağı ([LiveStoryService.lesson]; yalnız oturum açıkken istenir): kişinin ve çocuklarının
/// sıradaki dersi.
///
/// Kaynak `kayitlarim` (`KayitDto`; Başvurularım ile aynı önbellek). Sunucu her kaydın takvimini kendisi çözer: seans
/// kaydında seansın günü ve saati, gruplu kayıtta grubun ders günleri ve saati, yoksa programınki
/// (`baslangicTarihi`–`bitisTarihi` dönem, `dersGunleri` 1 Pazartesi … 7 Pazar, `baslangicSaati`–`bitisSaati`).
///
/// - Yalnız onaylı kayıtlar (`ONAYLANDI` ya da ödemesi alınmış `BEKLEMEDE`, `ApplicationMappers.status` ile aynı
///   kural); iptal, bekleme listesi, ödeme ya da belge bekleyen ve tamamlanan kayıt atlanır. Veli eşlik kaydı
///   (`veliKaydiMi`) çocuğun kaydıyla aynı derstir, ayrıca yazılmaz. Etkinlik ve kiralama ders sayılmaz.
/// - Her kaydın şimdiden sonraki ilk dersi (dönem ve deneme süresi içinde) bulunur; 7 gün içinde ders yoksa halka yok.
/// - En yakın ders gösterilir; bugün birden çok ders varsa bugünküler, en yakın önce, en çok
///   [LiveStoryService.perSource].
/// - Gösterilen derslerin dalı (`sporDaliSlug`: kartın ikonu ve rengi) program ayrıntısından, çocuğun adı
///   `profil/cocuklar`'dan okunur (yalnız gerektiğinde); okunamazsa o bilgi boş kalır.
///
/// Segment Başvurularım'a açılır (kayıt ayrıntısına giden bağlantı türü yok). Kimlik kayıt ve ders gününden
/// (`ders-<kayıt>-<yyyy-aa-gg>`): her ders yeni (görülmemiş) bir segmenttir.
extension _LessonStories on LiveStoryService {
  /// Ders sayılmayan kategori tipleri: etkinliğin kendi halkası var, kiralamada ders takvimi yok.
  static const _notLessons = {'ETKINLIK', 'KIRALAMA'};

  Future<_Source> _nextLesson(String lang) async {
    if (!LiveFeatures.on(LiveDomain.services)) return LiveStoryService._empty;
    final now = _now();
    final r = await _live.get(LiveEndpoints.registrations, parse: (d) => Json.list(d, (j) => j), cacheKey: 'live.kayitlarim');
    final lessons = <({Map<String, dynamic> json, DateTime start, DateTime? end})>[];
    final same = <String>{};
    for (final j in r.dataOrNull ?? const <Map<String, dynamic>>[]) {
      if (!_approved(j) || j['veliKaydiMi'] == true || _notLessons.contains(ContentMappers.str(j['kategoriTipi']))) continue;
      final next = _nextOf(j, now);
      if (next == null) continue;
      // Aynı ders (program, kişi, an) bir kez yazılır.
      if (!same.add('${ContentMappers.str(j['programId'])}|${ContentMappers.str(j['cocukId'])}|${next.start}')) continue;
      lessons.add((json: j, start: next.start, end: next.end));
    }
    if (lessons.isEmpty) return LiveStoryService._empty;
    lessons.sort((a, b) => a.start.compareTo(b.start));
    final shown = _sameDay(lessons.first.start, now)
        ? lessons.where((l) => _sameDay(l.start, now)).take(LiveStoryService.perSource).toList()
        : [lessons.first];

    final programIds = {for (final l in shown) ContentMappers.str(l.json['programId'])}.where((id) => id.isNotEmpty).toList();
    final hasChild = shown.any((l) => ContentMappers.str(l.json['cocukId']).isNotEmpty);
    final (branches, children) = await (
      Future.wait([for (final id in programIds) _lessonBranch(id)]),
      hasChild ? _childNames() : Future.value(const <String, String>{}),
    ).wait;
    final branchOf = {for (final (i, id) in programIds.indexed) id: branches[i]};
    return (
      slides: [
        for (final l in shown)
          _lessonSlide(
            l.json,
            start: l.start,
            end: l.end,
            now: now,
            lang: lang,
            branch: branchOf[ContentMappers.str(l.json['programId'])] ?? '',
            child: children[ContentMappers.str(l.json['cocukId'])] ?? '',
          ),
      ],
      badge: '',
    );
  }

  /// Programın spor dalı (`ProgramDetayDto.sporDaliSlug`); okunamazsa boş.
  Future<String> _lessonBranch(String programId) async {
    final r = await _live.get(
      LiveEndpoints.program(programId),
      parse: (d) => ContentMappers.str(ContentMappers.programBySlug(Json.map(d))['sporDaliSlug']),
      cacheKey: 'stories.program.$programId',
    );
    return r.dataOrNull ?? '';
  }

  /// Çocuk kimliği → adı (`profil/cocuklar`, profil ile aynı önbellek); okunamazsa boş.
  Future<Map<String, String>> _childNames() async {
    final r = await _live.get(
      LiveEndpoints.children,
      parse: (d) => {for (final j in Json.list(d, (j) => j)) ContentMappers.str(j['id']): ContentMappers.str(j['ad']).trim()},
      cacheKey: 'profile.children',
    );
    return r.dataOrNull ?? const {};
  }

  /// Onaylı kayıt: `ONAYLANDI` ya da ödemesi bekleyen / olmayan dışındaki `BEKLEMEDE` (`ApplicationMappers.status` →
  /// approved; o eşleyici bu kütüphanede içe aktarılmıyor).
  static bool _approved(Map<String, dynamic> j) => switch (ContentMappers.str(j['durum'])) {
    'ONAYLANDI' => true,
    'BEKLEMEDE' => !const {'BEKLEMEDE', 'YOK'}.contains(ContentMappers.str(j['odemeDurumu'])),
    _ => false,
  };

  /// Kaydın [now]'dan sonraki ilk dersi: dönem (`baslangicTarihi`–`bitisTarihi`) ve deneme süresi (`denemeBitis`)
  /// içinde, ders günlerinden birinde, başlangıcı [now] ya da sonrası ve 7 gün içinde. Tek günlük kayıtta (seans) gün
  /// listesine bakılmaz; gün listesi boşsa dönemin her günü ders sayılır. Saat yoksa ya da 7 günde ders yoksa null.
  static ({DateTime start, DateTime? end})? _nextOf(Map<String, dynamic> j, DateTime now) {
    final begin = _clock(j['baslangicSaati']);
    if (begin == null) return null;
    final finish = _clock(j['bitisSaati']);
    final from = _date(j['baslangicTarihi']);
    final to = _date(j['bitisTarihi']), trial = _date(j['denemeBitis']);
    final last = to == null || (trial != null && trial.isBefore(to)) ? trial : to;
    final single = from != null && to != null && !to.isAfter(from);
    final days = LiveStoryService._weekdays(j);
    final limit = now.add(const Duration(days: 7));
    for (var i = 0; i <= 7; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      if ((from != null && day.isBefore(from)) || (last != null && day.isAfter(last))) continue;
      if (!single && days.isNotEmpty && !days.contains(day.weekday)) continue;
      final start = DateTime(day.year, day.month, day.day, begin.h, begin.m);
      if (start.isBefore(now)) continue;
      if (!start.isBefore(limit)) return null;
      final end = finish == null ? null : DateTime(day.year, day.month, day.day, finish.h, finish.m);
      return (start: start, end: end != null && end.isAfter(start) ? end : null);
    }
    return null;
  }

  /// `TimeOnly` ("17:00:00") → saat ve dakika; yoksa null.
  static ({int h, int m})? _clock(Object? v) {
    final parts = ContentMappers.str(v).split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
    return h == null || m == null ? null : (h: h, m: m);
  }

  /// `DateOnly` ("2026-12-20") → yerel gün; yoksa null.
  static DateTime? _date(Object? v) {
    final d = DateTime.tryParse(ContentMappers.str(v));
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Ders segmenti: başlıkta program (tesis adı tekrarlanmaz), gövdede gün ve saat ile tesis ("Bugün 17:00 · Acemler
  /// BUSKİ Spor Tesisleri"); çocuğun kaydında başta çocuğun adı. Etiket kategori ("Cimnastik Spor Okulu"), motif dal.
  static StorySlide _lessonSlide(
    Map<String, dynamic> j, {
    required DateTime start,
    required DateTime? end,
    required DateTime now,
    required String lang,
    required String branch,
    required String child,
  }) {
    final place = ContentMappers.str(j['tesisAdi']).trim();
    final ymd = '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
    return StorySlide(
      id: 'ders-${ContentMappers.str(j['id'])}-$ymd',
      tag: 'app.lesson',
      title: LiveStoryService._withoutPlace(ContentMappers.str(j['programAdi']).trim(), place),
      body: [child, '${_dayWord(start, now, lang)} ${Fmt.time(start, lang)}', place].where((s) => s.isNotEmpty).join(' · '),
      ctaLabel: 'app.openLesson',
      link: const AppLink(type: 'applications'),
      theme: 'fresh',
      art: 'lesson',
      motif: branch,
      label: ContentMappers.str(j['kategoriAdi']).trim(),
      startsAt: start,
      endsAt: end,
      weekdays: LiveStoryService._weekdays(j),
      place: place,
    );
  }

  /// Gövdedeki gün: bugün, yarın ya da haftanın günü (kısa). Hikâye gövdesi düz metindir ve veri katmanında
  /// yerelleştirme yok: dillerin sözcüğü burada; kart aynı günü kendi metinleriyle yazar.
  static String _dayWord(DateTime at, DateTime now, String lang) {
    final (today, tomorrow) = switch (lang) {
      'en' => ('Today', 'Tomorrow'),
      'ar' => ('اليوم', 'غدًا'),
      'de' => ('Heute', 'Morgen'),
      'ru' => ('Сегодня', 'Завтра'),
      'zh' => ('今天', '明天'),
      _ => ('Bugün', 'Yarın'),
    };
    if (_sameDay(at, now)) return today;
    if (_sameDay(at, DateTime(now.year, now.month, now.day + 1))) return tomorrow;
    return Fmt.weekdayShort(at, lang);
  }
}
