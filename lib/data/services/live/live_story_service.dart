import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/live_features.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/utils/formatters.dart';
import '../../models/home/app_link.dart';
import '../../models/home/home_items.dart';
import '../../models/opportunities/opportunity.dart';
import '../../models/stories/story.dart';
import '../story_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/opportunity_mappers.dart';
import 'mappers/registration_mappers.dart';
import 'mappers/site_content_mappers.dart';

part 'stories/free_stories.dart';
part 'stories/lesson_stories.dart';
part 'stories/waitlist_stories.dart';
part 'stories/claim_stories.dart';
part 'stories/interest_stories.dart';

/// Bir kaynağın segmentleri ve halka çizimindeki kısa yazı.
typedef _Source = ({List<StorySlide> slides, String badge});

/// Keşfet hikâyeleri. Sunucuda hikâye ucu yok (`icerik/hikayeler` 404): halkalar canlı içerikten üretilir.
///
/// Kaynak başına bir halka (15 Ara 2026, tasarım A); kaynağın her öğesi o halkanın bir segmentidir:
/// - [opportunities]: yeni fırsatlar, `firsatlar?siralama=YENI` → fırsat ekranı
/// - [events]: yaklaşan etkinlikler, `programlar?tip=ETKINLIK`, bitmemiş olanlar, en yakın önce → etkinlik ekranı.
///   Halkanın takviminde en yakın etkinliğin günü yazar ([HomeStory.badge]).
/// - [registrations]: kaydı açık programlar (`programlar?sadeceKayitAcik=true`, kod ACIK ve yer var), en yeni açılan
///   önce, önce farklı tesislerden → program ekranı. Etkinlik halkasındaki program burada tekrar edilmez. Keşfet'teki
///   "aktif kurslar" kartları buraya taşındı (15 Ara 2026).
/// - [news] (`icerik/haberler`) ve [announcements] (`icerik/duyurular`) → içerik sayfası
///
/// Her kaynaktan en çok [perSource] segment. Kişi ilgi alanı seçtiyse fırsat, etkinlik, Kayıt açık ve Ücretsiz
/// halkalarında ilgi alanına uyanlar önce gelir (16 Ara 2026; bkz. `_Likes`), aralarında yukarıdaki sıra korunur.
/// Görülen segmentler cihazda tutulur ([seenKey], segment kimliğiyle);
/// görülmemiş segmenti olan halkalar önce gelir, aralarında kaynak sırası korunur. Okunamayan kaynak atlanır; hiçbiri
/// gelmezse halka listesi boştur (blok çizilmez). Yazar, etiket ve CTA `app.*` anahtarlarıdır, ekranda yerelleştirilir
/// (bkz. `storyText`). Haber ve duyuru segmenti kendi yayın anını taşır; tarihi olmayanın yaşı yazılmaz ([undated]).
///
/// Segment kimliği önceki tek hikâye kimliğiyle aynıdır (`firsat-<id>`, `etkinlik-<id>`, `news-<slug>`,
/// `ann-<slug>`): önceden görülenler görülmüş kalır, bu kimlikle gelen bağlantı yalnız o segmenti açar.
class LiveStoryService extends StoryService {
  LiveStoryService(
    super.live, {
    required CacheStore cache,
    String Function()? language,
    DateTime Function()? now,
    bool Function()? signedIn,
    Future<Set<String>> Function()? interests,
  }) : _live = live,
       _cache = cache,
       _language = language ?? _tr,
       _now = now ?? DateTime.now,
       _signedIn = signedIn ?? _guest,
       _interests = interests ?? _noInterests;

  static String _tr() => 'tr';
  static bool _guest() => false;
  static Future<Set<String>> _noInterests() async => const {};

  final DioClient _live;
  final CacheStore _cache;
  final String Function() _language;
  final DateTime Function() _now;

  /// Oturum açık mı? Kişiye özel kaynaklar ([lesson], [waitlist], [claims]) yalnız oturum açıkken istenir.
  final bool Function() _signedIn;

  /// Kişinin ilgi alanları, sunucu kodlarıyla (`SPOR`, `MUZIK` …). Okunamazsa boş sayılır: sıra değişmez.
  final Future<Set<String>> Function() _interests;

  static const seenKey = 'stories.seenIds';
  static const perSource = 3, maxSeen = 200;

  /// İlgi alanına göre seçilsin diye fırsat ve etkinlikte sunucudan istenen aday sayısı.
  static const candidates = 20;

  /// Halka (hikâye) kimlikleri, kaynak sırasıyla.
  static const opportunities = 'firsatlar',
      events = 'etkinlikler',
      registrations = 'kayitlar',
      news = 'haberler',
      announcements = 'duyurular',
      freeCourses = 'ucretsiz',
      lesson = 'dersim',
      waitlist = 'siran',
      claims = 'kuponlarim';

  /// Tarihsiz hikâyenin yayın anı (gelecekte: görüntüleyici yaş yazmaz).
  static final undated = DateTime.utc(9999);

  static const _empty = (slides: <StorySlide>[], badge: '');

  /// Son [ring] çağrısındaki halka hikâyeleri (kimliğe göre); [detail] buradan döner.
  final Map<String, Story> _stories = {};

  /// Keşfet'teki halkalar: görülmemiş segmenti olan önce, sonra kaynak sırası.
  Future<List<HomeStory>> ring() async {
    final lang = _language();
    // Kişiye özel kaynaklar yalnız oturum açıkken istenir (misafirde hiç gidilmez).
    final signedIn = _signedIn();
    Future<_Source> mine(Future<_Source> Function() source) => signedIn ? _safe(source) : Future.value(_empty);
    // İlgi alanları kaynaklarla aynı anda okunur; kaynak kendi isteği dönünce bekler.
    final likes = _likes();
    final (deals, upcoming, open, newsItems, notices, freeItems, lessonItems, offerItems, claimItems) = await (
      _safe(() => _deals(likes)),
      _safe(() => _events(lang, likes)),
      _safe(() => _registrations(lang, likes)),
      _safe(() => _news(LiveEndpoints.news, kind: 'news', tag: 'app.news', theme: 'fresh')),
      _safe(() => _news(LiveEndpoints.announcements, kind: 'ann', tag: 'app.announcement', theme: 'buan')),
      _safe(() => _freeCourses(lang, likes)),
      mine(() => _nextLesson(lang)),
      mine(() => _waitlistOffers(lang)),
      mine(() => _expiringClaims(lang)),
    ).wait;
    // Aynı program iki halkada görünmez; ilk gösteren halka alır: Etkinlikler, Kayıt açık, Ücretsiz. Kayıt açık ve
    // Ücretsiz yedek aday getirdiğinden boşalan yer dolar.
    final shown = {for (final s in upcoming.slides) s.link?.id};
    final registrationSlides = open.slides.where((s) => !shown.contains(s.link?.id)).take(perSource).toList();
    shown.addAll([for (final s in registrationSlides) s.link?.id]);
    final freeSlides = freeItems.slides.where((s) => !shown.contains(s.link?.id)).take(perSource).toList();
    // Sıra: kişiye özel ve süreli olanlar önce, sonra genel kaynaklar.
    final sources = [
      (waitlist, 'waitlist', 'bell', offerItems),
      (lesson, 'lesson', 'clock', lessonItems),
      (claims, 'claim', 'qr', claimItems),
      (opportunities, 'opportunity', 'tag', deals),
      (events, 'event', 'calendar', upcoming),
      (registrations, 'registration', 'ticket', (slides: registrationSlides, badge: '')),
      (freeCourses, 'free', 'gift', (slides: freeSlides, badge: freeItems.badge)),
      (news, 'news', 'book', newsItems),
      (announcements, 'announcement', 'megaphone', notices),
    ].where((s) => s.$4.slides.isNotEmpty).toList();
    final seen = _seen();
    _stories.clear();
    final ring = <HomeStory>[];
    for (final (id, kind, icon, source) in sources) {
      final slides = _withSeen(source.slides, seen);
      final dated = [for (final s in slides) ?s.publishedAt]..sort();
      _stories[id] = Story(
        id: id,
        author: 'app.club',
        authorInitials: 'GK',
        publishedAt: dated.lastOrNull ?? undated,
        slides: slides,
      );
      final flags = [for (final s in slides) s.seen];
      ring.add(
        HomeStory(
          id: id,
          label: id,
          kind: kind,
          icon: icon,
          slidesSeen: flags,
          seen: !flags.contains(false),
          badge: source.badge,
        ),
      );
    }
    return [...ring.where((h) => !h.seen), ...ring.where((h) => h.seen)];
  }

  @override
  Future<ApiResult<Story>> detail(String id) async {
    if (_find(id) == null) await ring(); // Keşfet açılmadan gelen bağlantı
    final story = _find(id);
    return story == null ? const Failure(NotFoundException()) : Success(story.copyWith(slides: _withSeen(story.slides, _seen())));
  }

  /// Halka hikâyesi; segment kimliği (önceki tek hikâye bağlantısı) yalnız o segmenti taşıyan hikâyeyi bulur.
  Story? _find(String id) {
    if (_stories[id] case final story?) return story;
    for (final story in _stories.values) {
      for (final s in story.slides) {
        if (s.id == id) return story.copyWith(id: id, publishedAt: s.publishedAt ?? undated, slides: [s]);
      }
    }
    return null;
  }

  /// Sunucuda görüldü ucu yok → cihazda, segment kimliğiyle (en son [maxSeen] kimlik).
  @override
  Future<ApiResult<void>> markSeen(String storyId, String slideId) async {
    final ids = [..._cache.readList(seenKey).where((s) => s != slideId), slideId];
    await _cache.writeList(seenKey, ids.length > maxSeen ? ids.sublist(ids.length - maxSeen) : ids);
    return const Success(null);
  }

  Set<String> _seen() => _cache.readList(seenKey).toSet();

  static List<StorySlide> _withSeen(List<StorySlide> slides, Set<String> seen) => [
    for (final s in slides) s.copyWith(seen: seen.contains(s.id)),
  ];

  /// Bir kaynağın beklenmedik hatası (ör. eşleme) diğerlerini düşürmez: o kaynak boş sayılır.
  static Future<_Source> _safe(Future<_Source> Function() source) async {
    try {
      return await source();
    } on Object {
      return _empty;
    }
  }

  /// İlgi alanları; okunamazsa (uç yayında değil, ağ hatası) seçim yok sayılır.
  Future<_Likes> _likes() async {
    try {
      return _Likes({for (final c in await _interests()) c.trim().toUpperCase()});
    } on Object {
      return _Likes.none;
    }
  }

  /// En yeni [candidates] fırsat; ilgi alanının kategorisindekiler önce, sonra en yeni.
  Future<_Source> _deals(Future<_Likes> likes) async {
    if (!LiveFeatures.on(LiveDomain.opportunities)) return _empty;
    final r = await _live.get(
      LiveEndpoints.opportunities,
      query: const {'siralama': 'YENI', 'sayfa': 1, 'boyut': candidates},
      // Fırsatın kendi görseli (`gorselUrl`) varsa hikâyede o, yoksa fırsat kartı (iş ortağı, indirim, son gün).
      parse: (d) => Json.list(d, OpportunityMappers.summary),
      cacheKey: 'stories.deals',
    );
    final like = await likes;
    final deals = like
        .first([
          for (final o in r.dataOrNull ?? const <Opportunity>[])
            if (o.id.isNotEmpty && o.title.isNotEmpty) o,
        ], (o) => like.deal(o.categoryId))
        .take(perSource)
        .toList();
    final slides = [
      for (final o in deals)
        StorySlide(
          id: 'firsat-${o.id}',
          tag: 'app.opportunity',
          title: o.title,
          body: [o.brand, o.discountLabel].where((s) => s.trim().isNotEmpty).join(' · '),
          ctaLabel: 'app.openOpportunity',
          link: AppLink(type: 'opportunity', id: o.id),
          theme: 'teal',
          imageUrl: o.imageUrl,
          art: 'deal',
          motif: o.categoryId,
          stamp: o.discountLabel,
          tone: o.tone,
          label: o.brand,
          logo: o.logoText,
          logoUrl: o.logoUrl,
          icon: OpportunityMappers.categoryIcon(o.categoryId),
          usage: o.claimType == ClaimType.qr ? 'qr' : 'code',
          endsAt: o.endsAt,
        ),
    ];
    return (slides: slides, badge: '');
  }

  /// Keşfet'teki etkinlik bloğuyla aynı süzgeç: bitiş günü (`bitisTarihi`, yoksa başlangıç) geçmemiş olanlar. En yakın
  /// önce; ilgi alanına uyan etkinlikler daha yakın olanların önüne geçer.
  Future<_Source> _events(String lang, Future<_Likes> likes) async {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    bool upcoming(Map<String, dynamic> j) {
      final end = DateTime.tryParse(ContentMappers.str(j['bitisTarihi'])) ?? ContentMappers.dateTime(j['baslangicTarihi'], null);
      return end == null || !end.isBefore(today);
    }

    final r = await _live.get(
      LiveEndpoints.programs,
      query: const {'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': candidates},
      parse: (d) => [
        for (final j in Json.list(d, (j) => j).where(ContentMappers.isEventProgram).where(upcoming)) (event: ContentMappers.homeEvent(j), json: j),
      ],
      cacheKey: 'stories.events',
    );
    final like = await likes;
    final events = like
        .first(
          _stableSort([...?r.dataOrNull], (a, b) => a.event.startsAt.compareTo(b.event.startsAt))
              .where((e) => e.event.id.isNotEmpty && e.event.title.isNotEmpty),
          (e) => like.program(e.json),
        )
        .take(perSource)
        .toList();
    return (
      slides: [for (final e in events) _eventSlide(e.json, lang)],
      badge: events.isEmpty ? '' : '${events.first.event.startsAt.day}',
    );
  }

  /// Kaydı açık programlar: ilgi alanına uyanlar önce; her grupta en yeni açılan önce (aynı anda açılanlar sunucu
  /// sırasıyla), önce her tesisten biri (aynı tesisin dört branşı halkayı doldurmasın).
  /// Etkinlikle çakışan çıkarılabilsin diye [perSource]'un iki katı aday döner. Başlıkta tesis adı tekrarlanmaz
  /// ("Acemler BUSKİ Spor Tesisleri – Güreş Spor Okulu – 5. Dönem" → "Güreş Spor Okulu – 5. Dönem"); tesis ve tarih
  /// aralığı gövdede. Program ekranı (`event` bağlantısı) kaydı ve kontenjanı gösterir; seans seçilerek satılan
  /// program (`kayitModeli: SEANS`, ör. kort kiralama) seans ekranına (`sessions`) açılır: tarih ve saat orada seçilir.
  Future<_Source> _registrations(String lang, Future<_Likes> likes) async {
    final r = await _live.get(
      LiveEndpoints.programs,
      query: const {'sadeceKayitAcik': true, 'sayfa': 1, 'boyut': 100},
      parse: (d) => Json.list(d, (j) => j).where((j) => RegistrationMappers.status(j).canApply).toList(),
      cacheKey: 'stories.registrations',
    );
    DateTime opened(Map<String, dynamic> j) => RegistrationMappers.status(j).salesStart ?? DateTime(0);
    final rows = _stableSort([
      for (final j in r.dataOrNull ?? const <Map<String, dynamic>>[])
        if (ContentMappers.str(j['id']).isNotEmpty && ContentMappers.str(j['ad']).isNotEmpty) j,
    ], (a, b) => opened(b).compareTo(opened(a)));
    List<Map<String, dynamic>> spread(Iterable<Map<String, dynamic>> group) {
      final firstPerPlace = <Map<String, dynamic>>[], rest = <Map<String, dynamic>>[], placesSeen = <String>{};
      for (final j in group) {
        (placesSeen.add(ContentMappers.str(j['tesisAdi'])) ? firstPerPlace : rest).add(j);
      }
      return [...firstPerPlace, ...rest];
    }

    final like = await likes;
    final ordered = [...spread(rows.where(like.program)), ...spread(rows.where((j) => !like.program(j)))];
    return (
      slides: [for (final j in ordered.take(perSource * 2)) _registrationSlide(j, lang)],
      badge: '',
    );
  }

  /// Kararlı sıralama: eşit olanlar gelen sırayı korur (`List.sort` 32 öğeden uzun listede bunu garanti etmez).
  static List<T> _stableSort<T>(List<T> rows, int Function(T a, T b) compare) {
    final indexed = rows.indexed.toList()
      ..sort((a, b) {
        final c = compare(a.$2, b.$2);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    return [for (final (_, row) in indexed) row];
  }

  /// Kaydı açık programın segmenti (Kayıt açık ve Ücretsiz halkaları): ders kartı (dal, günler, saat, yaş),
  /// program ekranına (seansla satılan kort kiralamada seans ekranına) açılır. [free] kartta "Ücretsiz" rozeti.
  static StorySlide _registrationSlide(
    Map<String, dynamic> j,
    String lang, {
    String idPrefix = 'kayit-',
    String tag = 'app.registration',
    bool free = false,
  }) {
    final (:time, :many) = _lessonTime(j);
    final from = DateTime.tryParse(ContentMappers.str(j['baslangicTarihi']));
    final to = DateTime.tryParse(ContentMappers.str(j['bitisTarihi']));
    final range = from == null
        ? ''
        : (to == null || to == from ? Fmt.dayMonth(from, lang) : '${Fmt.dayMonth(from, lang)} – ${Fmt.dayMonth(to, lang)}');
    return StorySlide(
      id: '$idPrefix${ContentMappers.str(j['id'])}',
      tag: tag,
      title: _withoutPlace(ContentMappers.str(j['ad']), ContentMappers.str(j['tesisAdi'])),
      body: [ContentMappers.str(j['tesisAdi']), range].where((s) => s.isNotEmpty).join(' · '),
      ctaLabel: 'app.register',
      link: AppLink(type: ContentMappers.sessionSale(j) ? 'sessions' : 'event', id: ContentMappers.str(j['id'])),
      theme: 'teal',
      imageUrl: ContentMappers.coverUrl(j),
      art: 'registration',
      motif: ContentMappers.str(j['sporDaliSlug']),
      stamp: time,
      manySlots: many,
      label: ContentMappers.str(j['kategoriAdi']),
      weekdays: _weekdays(j),
      minAge: _age(j['minYas']),
      maxAge: _age(j['maksYas']),
      free: free,
      place: ContentMappers.str(j['tesisAdi']),
    );
  }

  /// Etkinlik programının (`programlar?tip=ETKINLIK` kaydı) segmenti: bilet (gün, ay, kategori, saat) → etkinlik ekranı.
  static StorySlide _eventSlide(Map<String, dynamic> j, String lang) {
    final e = ContentMappers.homeEvent(j);
    return StorySlide(
      id: 'etkinlik-${e.id}',
      tag: 'app.event',
      title: e.title,
      body: [
        '${Fmt.dayMonth(e.startsAt, lang)}, ${Fmt.time(e.startsAt, lang)}',
        if (e.place.trim().isNotEmpty) e.place.trim(),
      ].join(' · '),
      ctaLabel: 'app.openEvent',
      link: AppLink(type: 'event', id: e.id),
      theme: 'fresh',
      imageUrl: ContentMappers.coverUrl(j),
      art: 'event',
      motif: ContentMappers.str(j['kategoriKodu']),
      stamp: '${e.startsAt.day}',
      label: ContentMappers.str(j['kategoriAdi']),
      startsAt: e.startsAt,
      place: e.place.trim(),
    );
  }

  /// Ders saati. Tek seans saati varsa o aralık ("15:00–17:00"); farklı saatlerde gruplar varsa (ya da saat saat satılan
  /// kort) en erken başlangıç ile en geç bitiş, `many` ile (kartta "09:00–18:00 arası"); seans listesi yoksa programın
  /// başlangıç ve bitiş saati; saat yoksa boş.
  static ({String time, bool many}) _lessonTime(Map<String, dynamic> j) {
    String hm(Object? v) {
      final t = ContentMappers.str(v);
      return t.length >= 5 ? t.substring(0, 5) : '';
    }

    String range(String from, String to) => from.isEmpty ? '' : (to.isEmpty ? from : '$from–$to');
    final sessions = j['seansSaatleri'];
    final slots = {
      if (sessions is List)
        for (final s in sessions.whereType<Map>())
          if (hm(s['baslangic']) case final from when from.isNotEmpty) (from: from, to: hm(s['bitis'])),
    };
    if (slots.isEmpty) return (time: range(hm(j['baslangicSaati']), hm(j['bitisSaati'])), many: false);
    // "HH:mm" metin olarak sıralanır.
    final from = (slots.map((s) => s.from).toList()..sort()).first;
    final to = (slots.map((s) => s.to).where((t) => t.isNotEmpty).toList()..sort()).lastOrNull ?? '';
    return (time: range(from, to), many: slots.length > 1);
  }

  /// Ders günleri (`seansGunleri`, yoksa `dersGunleri`): 1 Pazartesi … 7 Pazar, sıralı.
  static List<int> _weekdays(Map<String, dynamic> j) {
    final raw = j['seansGunleri'] is List && (j['seansGunleri'] as List).isNotEmpty ? j['seansGunleri'] : j['dersGunleri'];
    final days = {for (final d in raw is List ? raw : const []) int.tryParse(ContentMappers.str(d)) ?? 0};
    return [for (final d in days) if (d >= 1 && d <= 7) d]..sort();
  }

  static int? _age(Object? v) => switch (int.tryParse(ContentMappers.str(v))) {
    final age? when age > 0 => age,
    _ => null,
  };

  /// "Tesis – Branş – Dönem" → "Branş – Dönem".
  static String _withoutPlace(String name, String place) {
    for (final sep in [' – ', ' - ']) {
      final prefix = '$place$sep';
      if (place.isNotEmpty && name.startsWith(prefix) && name.length > prefix.length) return name.substring(prefix.length);
    }
    return name;
  }

  /// Haber ya da duyuru listesi (aynı `IcerikOzeti` biçimi); içerik sayfası slug ile açılır.
  Future<_Source> _news(String endpoint, {required String kind, required String tag, required String theme}) async {
    final r = await _live.get(
      endpoint,
      query: const {'limit': perSource},
      parse: (d) => [for (final j in Json.list(d, (j) => j)) ?SiteContentMappers.news(j)],
      cacheKey: 'stories.$kind',
    );
    final items = (r.dataOrNull ?? const []).where((n) => n.title.isNotEmpty).take(perSource).toList();
    return (
      slides: [
        for (final n in items)
          StorySlide(
            id: '$kind-${n.slug}',
            tag: tag,
            title: n.title,
            body: n.summary?.trim() ?? '',
            ctaLabel: 'app.read',
            link: AppLink(type: 'content', id: n.slug),
            theme: theme,
            publishedAt: n.publishedAt,
            imageUrl: n.imageUrl,
            art: kind == 'news' ? 'news' : 'announcement',
          ),
      ],
      badge: '',
    );
  }
}
