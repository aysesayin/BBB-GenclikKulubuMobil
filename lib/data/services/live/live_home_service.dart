import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/live_features.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../models/buan/buan_task.dart';
import '../../models/home/app_link.dart';
import '../../models/home/home_feed.dart';
import '../../models/home/home_items.dart';
import '../home_service.dart';
import '../notification_service.dart';
import 'mappers/buan_mappers.dart';
import 'mappers/content_mappers.dart';
import 'mappers/opportunity_mappers.dart';
import 'mappers/place_mappers.dart';

/// Keşfet akışı — **yalnız canlı veri** (mock yok); tasarımdaki bloklar korunur:
/// - `user`    ← oturumdaki kişi (misafirde null → "Gezgin")
/// - `unreadCount` ← `bildirimlerim` (yalnız girişliyken)
/// - `banners` ← `icerik/anasayfa` blokları, boşsa `icerik/duyurular`; öğenin `baglanti`'sı uygulama ekranına ya da
///   sitedeki sayfaya açılır
/// - `events`  ← `programlar?tip=ETKINLIK&sadeceKayitAcik=true` (en yakın [eventCount])
/// - `nearby`  ← `tesisler`: konum izni önceden verilmişse en yakın koordinatlı tesis + mesafe, yoksa ilk tesis
/// - `shortcuts` ← tasarımdaki 8 kısayol ([shortcuts]); canlıda karşılığı olmayan ekranlar "Yakında" rozetiyle çizilir
/// - `tasks`   ← `buan/gorevler`: yapılabilir görevler, bölüm sırasıyla (en çok [taskCount]); oturumla kişi durumu dolar
/// - `deals`   ← `firsatlar?siralama=ONERILEN` (en çok [dealCount])
/// - [soonBlocks] backend'de henüz yok (BUAN cüzdanı, hikâye, lig) → tasarımdaki yerinde "Yakında" kartı.
/// Görev ve fırsat boş gelirse blok çizilmez.
/// Hiçbir canlı çağrı yanıt vermezse (ör. çevrimdışı) ilk hata döner → hata / çevrimdışı durumu.
class LiveHomeService extends HomeService {
  /// [currentUser]: girişli kişi (misafirde null). [unreadCount]: okunmamış bildirim sayısı (misafirde çağrılmaz).
  /// [location]: izin önceden verilmişse cihaz konumu (izin istemez; yoksa null).
  LiveHomeService(
    super.live, {
    SessionUser? Function()? currentUser,
    Future<int> Function()? unreadCount,
    Future<(double, double)?> Function()? location,
  }) : _live = live,
       _currentUser = currentUser ?? _guest,
       _unreadCount = unreadCount ?? _zero,
       _location = location ?? _noLocation;

  /// DI kurulumu: oturum + bildirim servisi + izinli konum.
  factory LiveHomeService.withSession(
    DioClient live, {
    required SessionController session,
    required NotificationService notifications,
    Future<(double, double)?> Function()? location,
  }) => LiveHomeService(
    live,
    currentUser: () => session.isAuthenticated ? session.user : null,
    unreadCount: () async => (await notifications.list()).dataOrNull?.where((n) => n.unread).length ?? 0,
    location: location,
  );

  static SessionUser? _guest() => null;
  static Future<int> _zero() async => 0;
  static Future<(double, double)?> _noLocation() async => null;

  final DioClient _live;
  final SessionUser? Function() _currentUser;
  final Future<int> Function() _unreadCount;
  final Future<(double, double)?> Function() _location;

  static const eventCount = 4;
  static const facilityPageSize = 50;
  static const announcementLimit = 5;

  /// Konum beklenirken akış en çok bu kadar gecikir.
  static const locationTimeout = Duration(seconds: 2);

  static const taskCount = 4;
  static const dealCount = 6;

  /// Canlı API'den gelen bloklar.
  static Set<String> get liveBlocks => {
    'banners',
    'events',
    'nearby',
    'shortcuts',
    if (LiveFeatures.on(LiveDomain.buan)) 'tasks',
    if (LiveFeatures.on(LiveDomain.opportunities)) 'deals',
  };

  /// Backend'de karşılığı henüz olmayan bloklar; uç geldikçe buradan çıkar ve gerçek veriyle dolar.
  static List<String> get soonBlocks => [
    'wallet',
    'stories',
    if (!LiveFeatures.on(LiveDomain.buan)) 'tasks',
    if (!LiveFeatures.on(LiveDomain.opportunities)) 'deals',
    'league',
  ];

  @override
  Future<ApiResult<HomeFeed>> home() async {
    final (banners, events, facilities, unread, location, tasks, deals) = await (
      _banners(),
      _events(),
      _facilities(),
      _unread(),
      _safeLocation(),
      _tasks(),
      _deals(),
    ).wait;
    final failures = [banners.$2, events.$2, facilities.$2].nonNulls.toList();
    if (failures.length == 3) return Failure(failures.first);
    final u = _currentUser();
    return Success(
      HomeFeed(
        user: u == null ? null : HomeUser(firstName: u.firstName, lastName: u.lastName),
        unreadCount: unread,
        blocks: const [],
        banners: banners.$1,
        shortcuts: shortcuts(facilities.$1),
        events: events.$1,
        tasks: tasks.$1,
        deals: deals.$1,
        nearby: PlaceMappers.nearby(facilities.$1, at: location),
        // Mağaza derlemesinde yer tutucular gizliyse (YAKINDA=false) "Yakında" kartları ve cüzdan çipi çizilmez.
        soon: ApiConfig.hideComingSoon ? const [] : soonBlocks,
      ),
    );
  }

  /// Tasarımdaki 8 kısayol. Kimlik `app.*`: etiket ekranda yerelleştirilir. "Gençlik Merkezleri" adında
  /// "gençlik merkezi" geçen ilk tesise, yoksa haritaya açılır.
  static List<HomeShortcut> shortcuts(List<Map<String, dynamic>> facilities) {
    final youthCenter = facilities.where((j) => trLower(ContentMappers.str(j['ad'])).contains('gençlik merkezi')).firstOrNull;
    return [
      const HomeShortcut(id: 'app.map', label: 'Harita', icon: 'map', tone: 2, link: AppLink(type: 'map')),
      const HomeShortcut(id: 'app.events', label: 'Etkinlikler', icon: 'calendar', link: AppLink(type: 'events')),
      const HomeShortcut(id: 'app.pools', label: 'Havuzlar', icon: 'pool', tone: 3, link: AppLink(type: 'pools')),
      const HomeShortcut(
        id: 'app.sportsSchools',
        label: 'Spor Okulları',
        icon: 'ball',
        tone: 6,
        link: AppLink(type: 'sportsSchools'),
      ),
      const HomeShortcut(id: 'app.tennis', label: 'Tenis', icon: 'tennis', tone: 5, link: AppLink(type: 'sportsSchools')),
      HomeShortcut(
        id: 'app.youthCenters',
        label: 'Gençlik Merkezleri',
        icon: 'building',
        tone: 4,
        link: youthCenter == null ? const AppLink(type: 'map') : AppLink(type: 'place', id: PlaceMappers.id(youthCenter)),
      ),
      const HomeShortcut(id: 'app.games', label: 'Oyunlar', icon: 'game', link: AppLink(type: 'games')),
      const HomeShortcut(id: 'app.surveys', label: 'Anketler', icon: 'poll', tone: 2, link: AppLink(type: 'surveys')),
    ];
  }

  Future<int> _unread() => _currentUser() == null ? Future.value(0) : _unreadCount();

  /// Konum akışı bozmaz: hata ya da gecikme → null. `then` ile türü boş olabilir yapılır: çağıranın Future'ı
  /// `Future<(double, double)>` ise `onTimeout: () => null` çalışma anında tür hatası verirdi.
  Future<(double, double)?> _safeLocation() async {
    try {
      return await _location().then<(double, double)?>((v) => v).timeout(locationTimeout, onTimeout: () => null);
    } on Object {
      return null;
    }
  }

  /// Her blok: (veri, hata). Hata olsa da boş veriyle döner; tümü hatalıysa akış hata verir.
  Future<(List<HomeBanner>, AppException?)> _banners() async {
    final page = await _live.get(LiveEndpoints.homeContent, parse: Json.map, cacheKey: 'home.anasayfa');
    final fromPage = page.dataOrNull == null ? const <HomeBanner>[] : HomeContentMappers.bannersFromPage(page.dataOrNull!);
    if (fromPage.isNotEmpty) return (fromPage, null);
    final ann = await _live.get(
      LiveEndpoints.announcements,
      query: const {'limit': announcementLimit},
      parse: (d) => Json.list(d, HomeContentMappers.announcement),
      cacheKey: 'home.duyurular',
    );
    return (ann.dataOrNull ?? const <HomeBanner>[], page.errorOrNull ?? ann.errorOrNull);
  }

  Future<(List<HomeEvent>, AppException?)> _events() async {
    final r = await _live.get(
      LiveEndpoints.programs,
      query: const {'tip': ContentMappers.eventCategoryType, 'sadeceKayitAcik': true, 'sayfa': 1, 'boyut': 50},
      parse: (d) => Json.list(d, (j) => j).where(ContentMappers.isEventProgram).map(ContentMappers.homeEvent).toList(),
      cacheKey: 'home.events',
    );
    final items = [...?r.dataOrNull]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return (items.take(eventCount).toList(), r.errorOrNull);
  }

  Future<(List<Map<String, dynamic>>, AppException?)> _facilities() async {
    final r = await _live.get(
      LiveEndpoints.facilities,
      query: const {'sayfa': 1, 'boyut': facilityPageSize},
      parse: (d) => Json.list(d, (j) => j),
      cacheKey: 'home.nearby',
    );
    return (r.dataOrNull ?? const <Map<String, dynamic>>[], r.errorOrNull);
  }

  /// "Bugünün Görevleri": yapılabilir BU'AN görevleri, bölüm sırasıyla (günlük önce). BU'AN canlıya bağlı değilse boş.
  Future<(List<HomeTask>, AppException?)> _tasks() async {
    if (!LiveFeatures.on(LiveDomain.buan)) return (const <HomeTask>[], null);
    final r = await _live.get(
      LiveEndpoints.buanTasks,
      parse: (d) => [
        for (final g in BuanMappers.groups(d))
          for (final t in g.tasks)
            if (t.status == BuanTaskStatus.available) BuanMappers.homeTask(t),
      ].take(taskCount).toList(),
      cacheKey: 'home.tasks',
    );
    return (r.dataOrNull ?? const <HomeTask>[], r.errorOrNull);
  }

  /// "Sana Özel Fırsatlar": önerilen sırayla ilk [dealCount] fırsat. Fırsatlar canlıya bağlı değilse boş.
  Future<(List<HomeDeal>, AppException?)> _deals() async {
    if (!LiveFeatures.on(LiveDomain.opportunities)) return (const <HomeDeal>[], null);
    final r = await _live.get(
      LiveEndpoints.opportunities,
      query: const {'siralama': 'ONERILEN', 'sayfa': 1, 'boyut': dealCount},
      parse: (d) => Json.list(d, OpportunityMappers.homeDeal),
      cacheKey: 'home.deals',
    );
    return (r.dataOrNull ?? const <HomeDeal>[], r.errorOrNull);
  }
}
