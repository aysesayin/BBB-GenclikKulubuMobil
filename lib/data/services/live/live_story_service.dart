import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/live_features.dart';
import '../../../core/storage/cache_store.dart';
import '../../../core/utils/formatters.dart';
import '../../models/home/app_link.dart';
import '../../models/home/home_items.dart';
import '../../models/stories/story.dart';
import '../story_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/opportunity_mappers.dart';
import 'mappers/site_content_mappers.dart';

/// Keşfet hikâyeleri. Sunucuda hikâye ucu yok (`icerik/hikayeler` 404): halkalar canlı içerikten üretilir.
/// - yeni fırsatlar: `firsatlar?siralama=YENI` → fırsat ekranı
/// - yaklaşan etkinlikler: `programlar?tip=ETKINLIK`, bitmemiş olanlar, en yakın önce → etkinlik ekranı
/// - haberler (`icerik/haberler`) ve duyurular (`icerik/duyurular`) → içerik sayfası
///
/// Kaynaklar sırayla harmanlanır (her birinden en çok [perSource], toplam en çok [maxStories]); her öğe tek
/// segmentlik bir hikâyedir. Görülenler cihazda tutulur ([seenKey]); görülmemiş halkalar önce gelir. Okunamayan kaynak
/// atlanır; hiçbiri gelmezse halka listesi boştur (blok çizilmez). Yazar, etiket ve CTA `app.*` anahtarlarıdır, ekranda
/// yerelleştirilir (bkz. `storyText`). Tarihi olmayan hikâyenin yayın anı [undated]: yaş etiketi gösterilmez.
class LiveStoryService extends StoryService {
  LiveStoryService(super.live, {required CacheStore cache, String Function()? language, DateTime Function()? now})
    : _live = live,
      _cache = cache,
      _language = language ?? _tr,
      _now = now ?? DateTime.now;

  static String _tr() => 'tr';

  final DioClient _live;
  final CacheStore _cache;
  final String Function() _language;
  final DateTime Function() _now;

  static const seenKey = 'stories.seenIds';
  static const perSource = 3, maxStories = 8, maxSeen = 200;

  /// Tarihsiz hikâyenin yayın anı (gelecekte: görüntüleyici yaş yazmaz).
  static final undated = DateTime.utc(9999);

  /// Son [ring] çağrısındaki hikâyeler (kimliğe göre); [detail] buradan döner.
  final Map<String, Story> _stories = {};

  /// Keşfet'teki halkalar: görülmemiş önce, sonra kaynak sırası.
  Future<List<HomeStory>> ring() async {
    final lang = _language();
    final (deals, events, news, announcements) = await (
      _safe(_deals),
      _safe(() => _events(lang)),
      _safe(() => _news(LiveEndpoints.news, kind: 'news', tag: 'app.news', theme: 'fresh', icon: 'book')),
      _safe(() => _news(LiveEndpoints.announcements, kind: 'ann', tag: 'app.announcement', theme: 'buan', icon: 'megaphone')),
    ).wait;
    final sources = [deals, events, news, announcements];
    final mixed = <(HomeStory, Story)>[
      for (var i = 0; i < perSource; i++)
        for (final s in sources)
          if (i < s.length) s[i],
    ].take(maxStories).toList();
    _stories
      ..clear()
      ..addEntries(mixed.map((e) => MapEntry(e.$2.id, e.$2)));
    final seen = _cache.readList(seenKey).toSet();
    final ring = [for (final (h, _) in mixed) h.copyWith(seen: seen.contains(h.id))];
    return [...ring.where((h) => !h.seen), ...ring.where((h) => h.seen)];
  }

  @override
  Future<ApiResult<Story>> detail(String id) async {
    if (!_stories.containsKey(id)) await ring(); // Keşfet açılmadan gelen bağlantı
    final story = _stories[id];
    return story == null ? const Failure(NotFoundException()) : Success(story);
  }

  /// Sunucuda görüldü ucu yok → cihazda (en son [maxSeen] kimlik).
  @override
  Future<ApiResult<void>> markSeen(String id) async {
    final ids = [..._cache.readList(seenKey).where((s) => s != id), id];
    await _cache.writeList(seenKey, ids.length > maxSeen ? ids.sublist(ids.length - maxSeen) : ids);
    return const Success(null);
  }

  /// Bir kaynağın beklenmedik hatası (ör. eşleme) diğerlerini düşürmez: o kaynak boş sayılır.
  static Future<List<(HomeStory, Story)>> _safe(Future<List<(HomeStory, Story)>> Function() source) async {
    try {
      return await source();
    } on Object {
      return const [];
    }
  }

  static Story _story(String id, {required DateTime publishedAt, required StorySlide slide}) =>
      Story(id: id, author: 'app.club', authorInitials: 'GK', publishedAt: publishedAt, slides: [slide]);

  Future<List<(HomeStory, Story)>> _deals() async {
    if (!LiveFeatures.on(LiveDomain.opportunities)) return const [];
    final r = await _live.get(
      LiveEndpoints.opportunities,
      query: const {'siralama': 'YENI', 'sayfa': 1, 'boyut': perSource},
      parse: (d) => Json.list(d, OpportunityMappers.homeDeal),
      cacheKey: 'stories.deals',
    );
    return [
      for (final d in r.dataOrNull ?? const <HomeDeal>[])
        if (d.id.isNotEmpty && d.title.isNotEmpty)
          (
            HomeStory(id: 'firsat-${d.id}', label: d.brand.isEmpty ? d.title : d.brand, icon: 'tag', tone: d.tone.clamp(1, 6)),
            _story(
              'firsat-${d.id}',
              publishedAt: undated,
              slide: StorySlide(
                id: 'firsat-${d.id}',
                tag: 'app.opportunity',
                title: d.title,
                body: [d.brand, d.badge].where((s) => s.trim().isNotEmpty).join(' · '),
                ctaLabel: 'app.openOpportunity',
                link: AppLink(type: 'opportunity', id: d.id),
                theme: 'teal',
              ),
            ),
          ),
    ].take(perSource).toList();
  }

  /// Keşfet'teki etkinlik bloğuyla aynı süzgeç: bitiş günü (`bitisTarihi`, yoksa başlangıç) geçmemiş olanlar.
  Future<List<(HomeStory, Story)>> _events(String lang) async {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    bool upcoming(Map<String, dynamic> j) {
      final end = DateTime.tryParse(ContentMappers.str(j['bitisTarihi'])) ?? ContentMappers.dateTime(j['baslangicTarihi'], null);
      return end == null || !end.isBefore(today);
    }

    final r = await _live.get(
      LiveEndpoints.programs,
      query: const {'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': 20},
      parse: (d) => Json.list(d, (j) => j).where(ContentMappers.isEventProgram).where(upcoming).map(ContentMappers.homeEvent).toList(),
      cacheKey: 'stories.events',
    );
    final events = [...?r.dataOrNull]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return [
      for (final e in events.where((e) => e.id.isNotEmpty && e.title.isNotEmpty).take(perSource))
        (
          HomeStory(id: 'etkinlik-${e.id}', label: e.title, icon: 'calendar', tone: e.tone.clamp(1, 6)),
          _story(
            'etkinlik-${e.id}',
            publishedAt: undated,
            slide: StorySlide(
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
            ),
          ),
        ),
    ];
  }

  /// Haber ya da duyuru listesi (aynı `IcerikOzeti` biçimi); içerik sayfası slug ile açılır.
  Future<List<(HomeStory, Story)>> _news(
    String endpoint, {
    required String kind,
    required String tag,
    required String theme,
    required String icon,
  }) async {
    final r = await _live.get(
      endpoint,
      query: const {'limit': perSource},
      parse: (d) => [for (final j in Json.list(d, (j) => j)) ?SiteContentMappers.news(j)],
      cacheKey: 'stories.$kind',
    );
    return [
      for (final n in (r.dataOrNull ?? const []).where((n) => n.title.isNotEmpty).take(perSource))
        (
          HomeStory(id: '$kind-${n.slug}', label: n.title, icon: icon, tone: ContentMappers.toneIndex(n.slug)),
          _story(
            '$kind-${n.slug}',
            publishedAt: n.publishedAt ?? undated,
            slide: StorySlide(
              id: '$kind-${n.slug}',
              tag: tag,
              title: n.title,
              body: n.summary?.trim() ?? '',
              ctaLabel: 'app.read',
              link: AppLink(type: 'content', id: n.slug),
              theme: theme,
            ),
          ),
        ),
    ];
  }
}
