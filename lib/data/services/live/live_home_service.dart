import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/live_features.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/server_time.dart';
import '../../models/buan/buan_task.dart';
import '../../models/home/app_link.dart';
import '../../models/home/home_feed.dart';
import '../../models/home/home_items.dart';
import '../../models/projects/project.dart';
import '../home_service.dart';
import '../notification_service.dart';
import 'live_buan_service.dart';
import 'mappers/buan_mappers.dart';
import 'mappers/content_mappers.dart';
import 'mappers/opportunity_mappers.dart';
import 'mappers/place_mappers.dart';
import 'mappers/profile_mappers.dart';
import 'mappers/project_mappers.dart';

/// Keşfet akışı — **yalnız canlı veri** (mock yok); tasarımdaki bloklar korunur:
/// - `user`    ← oturumdaki kişi (misafirde null → "Gezgin")
/// - `unreadCount` ← `bildirimlerim/okunmamis-sayisi` (yalnız girişliyken)
/// - `streak`  ← `buan/seri` `gun` (yalnız girişliyken; başlıktaki seri çipi)
/// - `wallet`  ← başlıktaki BU'AN puanı, BU'AN ekranındaki gibi: hediye pazarı açıksa `hediye-bakiyem` harcanabilir,
///   değilse `puanlarim` kazanılan toplam (yalnız girişliyken); ikisi de okunamazsa null → çip çizilmez
/// - `banners` ← `icerik/anasayfa` blokları (sitedeki hero slaytları + blok öğeleri), boşsa `icerik/duyurular`;
///   öğenin `baglanti`'sı / slayt butonu uygulama ekranına ya da sitedeki sayfaya açılır
/// - `events`  ← `programlar?tip=ETKINLIK` (sitedeki etkinlik vitrini gibi; bitmiş olan elenir, en yakın [eventCount])
/// - `nearby`  ← `tesisler`: konum izni önceden verilmişse en yakın 3 koordinatlı tesis + mesafe, yoksa ilk 3 tesis
/// - `shortcuts` ← tasarımdaki 8 kısayol ([shortcuts]); canlıda karşılığı olmayan ekrana giden kısayol çizilmez
/// - `tasks`   ← `buan/gorevler`: uygulamada tamamlanabilen ([BuanMappers.listable]) yapılabilir görevler, bölüm
///   sırasıyla (en çok [taskCount]); adım ve uygulama girişi yalnız `buan/mobil-durumu` açıkken. Görev yoksa ya da
///   BU'AN kapalıysa blok hiç çizilmez
/// - `deals`   ← `firsatlar?siralama=ONERILEN` (en çok [dealCount])
/// - `league` ← `buan/lig?kapsam=GENEL` (yalnız lige katılan girişli kişi; katılmayana kart çizilmez)
/// - `projects` ← `projeler`: panelde "menüde göster" açık etkin projeler (sitedeki menü grubu gibi); hata akışı bozmaz
/// - `stories` ← kurucudaki `stories` (canlıda `LiveStoryService.ring`: yeni fırsat, yaklaşan etkinlik, haber, duyuru)
/// Okunamayan ya da boş gelen blok çizilmez ("Yakında" kartı yok).
/// Hiçbir canlı çağrı yanıt vermezse (ör. çevrimdışı) ilk hata döner → hata / çevrimdışı durumu.
class LiveHomeService extends HomeService {
  /// [currentUser]: girişli kişi (misafirde null). [unreadCount]: okunmamış bildirim sayısı (misafirde çağrılmaz).
  /// [location]: izin önceden verilmişse cihaz konumu (izin istemez; yoksa null). [now]: bitmiş etkinliği elemek için
  /// bugün (test). [stories]: hikâye halkaları (hata akışı bozmaz; verilmezse blok çizilmez). [refreshUser]: akış her
  /// yüklenirken oturum kullanıcısının görselini tazeler; akış bunu beklemez.
  LiveHomeService(
    super.live, {
    SessionUser? Function()? currentUser,
    Future<int> Function()? unreadCount,
    Future<(double, double)?> Function()? location,
    Future<List<HomeStory>> Function()? stories,
    Future<void> Function()? refreshUser,
    DateTime Function()? now,
  }) : _live = live,
       _currentUser = currentUser ?? _guest,
       _unreadCount = unreadCount ?? _zero,
       _location = location ?? _noLocation,
       _storyRing = stories ?? _noStories,
       _refreshUser = refreshUser,
       _now = now ?? DateTime.now;

  /// DI kurulumu: oturum + bildirim servisi + izinli konum.
  factory LiveHomeService.withSession(
    DioClient live, {
    required SessionController session,
    required NotificationService notifications,
    Future<(double, double)?> Function()? location,
    Future<List<HomeStory>> Function()? stories,
  }) => LiveHomeService(
    live,
    currentUser: () => session.isAuthenticated ? session.user : null,
    unreadCount: () async => (await notifications.unreadCount()).dataOrNull ?? 0,
    location: location,
    stories: stories,
    refreshUser: () => syncAvatar(live, session),
  );

  /// Profil görseli sitede ya da Bursa Hesabı'nda değişmiş olabilir: `profil` ucundaki güncel adres oturuma yazılır
  /// (başlıktaki avatar oturumdan okur). Okunamazsa eldeki görsel kalır; istek sürerken kişi değiştiyse ya da görseli
  /// uygulamada değiştirdiyse yanıt eskidir, yazılmaz.
  static Future<void> syncAvatar(DioClient live, SessionController session) async {
    final before = session.user;
    final r = await live.get(LiveEndpoints.profile, parse: (d) => ProfileMappers.avatarUrl(Json.map(d)['avatarUrl']));
    if (r case Success(:final data) when session.user?.id == before?.id && session.user?.avatarUrl == before?.avatarUrl) {
      await session.updateAvatar(data);
    }
  }

  static SessionUser? _guest() => null;
  static Future<int> _zero() async => 0;
  static Future<(double, double)?> _noLocation() async => null;
  static Future<List<HomeStory>> _noStories() async => const [];

  final DioClient _live;
  final SessionUser? Function() _currentUser;
  final Future<int> Function() _unreadCount;
  final Future<(double, double)?> Function() _location;
  final Future<List<HomeStory>> Function() _storyRing;
  final Future<void> Function()? _refreshUser;
  final DateTime Function() _now;

  static const eventCount = 4;
  static const facilityPageSize = 50;
  static const announcementLimit = 5;

  /// Konum beklenirken akış en çok bu kadar gecikir.
  static const locationTimeout = Duration(seconds: 2);

  /// Asıl içerik geldikten sonra ek bölümler (hikâye, proje, puan, seri, lig, okunmamış sayısı) en çok bu kadar
  /// beklenir: yanıt vermeyen tek uç hazır sayfayı iskelette tutmaz. Yetişmeyen bölüm gelince akışa eklenir
  /// ([lateSections]).
  static const optionalTimeout = Duration(seconds: 3);

  static const taskCount = 4;
  static const dealCount = 6;

  /// Canlı API'den gelen bloklar.
  static Set<String> get liveBlocks => {
    'banners',
    'events',
    'nearby',
    'shortcuts',
    'projects',
    if (LiveFeatures.on(LiveDomain.buan)) 'tasks',
    if (LiveFeatures.on(LiveDomain.opportunities)) 'deals',
  };

  @override
  Future<ApiResult<HomeFeed>> home() async {
    if (_currentUser() != null) _refreshUser?.call().ignore();
    // Hepsi aynı anda koşar; ek bölümler asıl içerikten sonra sınırlı süre beklenir.
    final extras = <HomeSection, Future<HomeFeed>>{
      HomeSection.unread: _unread().then((v) => HomeFeed(unreadCount: v)),
      HomeSection.streak: _streak().then((v) => HomeFeed(streak: v)),
      HomeSection.league: _league().then((v) => HomeFeed(league: v)),
      HomeSection.points: _points().then((v) => HomeFeed(wallet: v == null ? null : HomeWallet(balance: v))),
      HomeSection.stories: _stories().then((v) => HomeFeed(stories: v)),
      HomeSection.projects: _projects().then((v) => HomeFeed(projects: v)),
    };
    // Geç kalan bölümü dinleyen kalmayabilir (sayfa kapandı): hatası yakalanmamış hata sayılmasın.
    for (final f in extras.values) {
      f.ignore();
    }
    final (banners, events, facilities, location, tasks, deals) = await (
      _banners(),
      _events(),
      _facilities(),
      _safeLocation(),
      _tasks(),
      _deals(),
    ).wait;
    final arrived = <HomeSection, HomeFeed>{};
    await Future.wait([
      for (final MapEntry(key: section, value: f) in extras.entries)
        f.then((v) => arrived[section] = v).timeout(optionalTimeout, onTimeout: () => const HomeFeed()),
    ]);
    // Süre dolduktan sonra gelen bölüm [arrived]'a da yazılır; hangilerinin geç kaldığı şimdi saptanır.
    final late = {
      for (final MapEntry(key: section, value: f) in extras.entries)
        if (!arrived.containsKey(section)) section: f,
    };
    final failures = [banners.$2, events.$2, facilities.$2].nonNulls.toList();
    if (failures.length == 3) return Failure(failures.first);
    final u = _currentUser();
    var feed = HomeFeed(
      user: u == null ? null : HomeUser(firstName: u.firstName, lastName: u.lastName),
      blocks: const [],
      banners: banners.$1,
      shortcuts: shortcuts(),
      events: events.$1,
      tasks: tasks.$1,
      deals: deals.$1,
      nearby: PlaceMappers.nearby(facilities.$1, at: location),
    );
    for (final MapEntry(key: section, value: from) in arrived.entries) {
      feed = section.copy(feed, from);
    }
    _late[feed] = late;
    return Success(feed);
  }

  /// Dönen akışın yetişmeyen bölümleri; akış nesnesine bağlı, o bırakılınca düşer.
  final _late = Expando<Map<HomeSection, Future<HomeFeed>>>();

  @override
  Map<HomeSection, Future<HomeFeed>> lateSections(HomeFeed feed) => _late[feed] ?? const {};

  /// Görev ilerleyince akışın tamamı (20'den çok istek) yerine yalnız BU'AN bölümleri istenir; okunamayan bölüm eskisi
  /// gibi kalır.
  @override
  Future<ApiResult<HomeFeed>> refreshBuan(HomeFeed shown) async {
    final (tasks, streak, league, points) = await (_tasks(), _streak(), _league(), _points()).wait;
    if (tasks.$2 case final error?) return Failure(error);
    return Success(
      shown.copyWith(
        tasks: tasks.$1,
        streak: streak ?? shown.streak,
        league: league ?? shown.league,
        wallet: points == null ? shown.wallet : HomeWallet(balance: points),
      ),
    );
  }

  /// Tasarımdaki 8 kısayol. Kimlik `app.*`: etiket ekranda yerelleştirilir. "Gençlik Merkezleri" tüm gençlik
  /// merkezlerinin listesine açılır.
  static List<HomeShortcut> shortcuts() {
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
      const HomeShortcut(id: 'app.tennis', label: 'Tenis', icon: 'tennis', tone: 5, link: AppLink(type: 'tennis')),
      const HomeShortcut(
        id: 'app.youthCenters',
        label: 'Gençlik Merkezleri',
        icon: 'building',
        tone: 4,
        link: AppLink(type: 'youthCenters'),
      ),
      const HomeShortcut(id: 'app.games', label: 'Oyunlar', icon: 'game', link: AppLink(type: 'games')),
      const HomeShortcut(id: 'app.surveys', label: 'Anketler', icon: 'poll', tone: 2, link: AppLink(type: 'surveys')),
    ];
  }

  /// Lig kartı: `buan/lig?kapsam=GENEL`; yalnız lige katılan için kart (bkz. [BuanMappers.homeLeague]). Hata akışı
  /// bozmaz (kart çizilmez).
  Future<HomeLeague?> _league() async {
    if (_currentUser() == null || !LiveFeatures.on(LiveDomain.buan)) return null;
    final r = await _live.get(LiveEndpoints.buanLeague, query: {'kapsam': 'GENEL'}, parse: (d) => BuanMappers.league(Json.map(d)));
    return r.dataOrNull == null ? null : BuanMappers.homeLeague(r.dataOrNull!, now: _now());
  }

  /// Başlıktaki seri çipi: `buan/seri` gün sayısı (yalnız girişliyken ve BU'AN açıkken). Hata akışı bozmaz → null
  /// (çip çizilmez).
  Future<int?> _streak() async {
    if (_currentUser() == null || !LiveFeatures.on(LiveDomain.buan)) return null;
    final r = await _live.get(LiveEndpoints.buanStreak, parse: (d) => BuanMappers.streak(Json.map(d)), cacheKey: 'home.streak');
    return r.dataOrNull?.days;
  }

  /// Başlıktaki BU'AN puanı (BU'AN ekranının üstündekiyle aynı kaynak): hediye pazarı açıksa harcanabilir bakiye,
  /// değilse ya da okunamazsa `puanlarim` kazanılan toplam. Hata akışı bozmaz → null (çip çizilmez). Pazar durumu ve
  /// bakiye aynı anda istenir (pazar kapalıyken bakiye ucu 503 döner, kullanılmaz).
  Future<int?> _points() async {
    if (_currentUser() == null || !LiveFeatures.on(LiveDomain.buan)) return null;
    final (market, balance) = await (
      _live.get(LiveEndpoints.giftMarket, parse: Json.map),
      _live.get(LiveEndpoints.giftBalance, parse: (d) => (Json.map(d)['harcanabilir'] as num?)?.toInt()),
    ).wait;
    if (market.dataOrNull?['etkin'] == true) {
      if (balance.dataOrNull case final int balance) return balance;
    }
    final r = await _live.get(
      LiveEndpoints.myPoints,
      query: {'sayfa': 1, 'boyut': LiveBuanService.historyPageSize},
      parse: (d) => BuanMappers.points(Json.map(d)),
      cacheKey: 'buan.points',
    );
    return r.dataOrNull?.earned;
  }

  /// Projeler bölümü: menüde gösterilecek projeler, sunucu (panel) sırasıyla. Okunamazsa bölüm çizilmez.
  Future<List<ProjectSummary>> _projects() async {
    final r = await _live.get(LiveEndpoints.projects, parse: ProjectMappers.summaries, cacheKey: 'live.projeler');
    final shown = [...?r.dataOrNull?.where((p) => p.showInMenu)];
    // Kartın kulvarları projenin tesisleri: liste ucu vermez, her proje için üst bilgi istenir (proje sayfasıyla aynı
    // önbellek). Okunamazsa kart kulvarsız çizilir.
    final details = await Future.wait([
      for (final p in shown)
        _live.get(
          LiveEndpoints.project(p.slug),
          parse: (d) => ProjectMappers.detail(Map<String, dynamic>.from(d as Map)),
          cacheKey: 'live.proje.${p.slug}',
        ),
    ]);
    return [
      for (var i = 0; i < shown.length; i++)
        shown[i].copyWith(facilities: [...?details[i].dataOrNull?.facilities.where((f) => f.name.isNotEmpty)]),
    ];
  }

  /// Hikâye halkaları; hata akışı bozmaz → boş (blok çizilmez).
  Future<List<HomeStory>> _stories() async {
    try {
      return await _storyRing();
    } on Object {
      return const [];
    }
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
    final page = await _live.get(
      LiveEndpoints.homeContent,
      // Panelde "yalnız web" işaretli slider uygulamada gelmez.
      query: const {'platform': 'MOBIL'},
      parse: Json.map,
      cacheKey: 'home.anasayfa',
    );
    final fromPage = page.dataOrNull == null
        ? const <HomeBanner>[]
        : HomeContentMappers.bannersFromPage(page.dataOrNull!, signedIn: _currentUser() != null);
    if (fromPage.isNotEmpty) return (fromPage, null);
    final ann = await _live.get(
      LiveEndpoints.announcements,
      query: const {'limit': announcementLimit},
      parse: (d) => Json.list(d, HomeContentMappers.announcement),
      cacheKey: 'home.duyurular',
    );
    return (ann.dataOrNull ?? const <HomeBanner>[], page.errorOrNull ?? ann.errorOrNull);
  }

  /// Sitedeki ana sayfa vitrini gibi kayıt durumuna bakılmaz (süren kamp da görünür); sunucu iptal dışındaki her
  /// durumu döndüğünden bitiş günü (`bitisTarihi`, yoksa başlangıç) geçmiş olan elenir.
  Future<(List<HomeEvent>, AppException?)> _events() async {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    bool upcoming(Map<String, dynamic> j) {
      final end = parseGun(j['bitisTarihi']) ?? ContentMappers.dateTime(j['baslangicTarihi'], null);
      return end == null || !end.isBefore(today);
    }

    final r = await _live.get(
      LiveEndpoints.programs,
      query: const {'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': 50},
      parse: (d) => Json.list(d, (j) => j).where(ContentMappers.isEventProgram).where(upcoming).map(ContentMappers.homeEvent).toList(),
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

  /// "Bugünün Görevleri": uygulamada tamamlanabilen yapılabilir BU'AN görevleri, bölüm sırasıyla (günlük önce).
  /// İzlenen işi "Yaptım, bildir" ile beyan ettiren görev gelmez; adım ve uygulama girişi mobil BU'AN açıksa gelir.
  /// BU'AN canlıya bağlı değilse boş (blok çizilmez).
  Future<(List<HomeTask>, AppException?)> _tasks() async {
    if (!LiveFeatures.on(LiveDomain.buan)) return (const <HomeTask>[], null);
    final (mobile, r) = await (
      LiveBuanService.mobileEnabled(_live),
      _live.get(LiveEndpoints.buanTasks, parse: BuanMappers.groups, cacheKey: 'home.tasks'),
    ).wait;
    final tasks = [
      for (final g in r.dataOrNull ?? const <BuanTaskGroup>[])
        for (final t in g.tasks)
          if (t.status == BuanTaskStatus.available && BuanMappers.listable(t, mobile: mobile)) BuanMappers.homeTask(t),
    ].take(taskCount).toList();
    return (tasks, r.errorOrNull);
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
