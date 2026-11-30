import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/session/session_controller.dart';
import '../../models/home/home_feed.dart';
import '../../models/home/home_items.dart';
import '../home_service.dart';
import '../notification_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/place_mappers.dart';

/// Keşfet akışı — **yalnız canlı veri** (mock yok):
/// - `user`    ← oturumdaki kişi (misafirde null → "Gezgin")
/// - `unreadCount` ← `bildirimlerim` (yalnız girişliyken)
/// - `banners` ← `icerik/anasayfa` blokları, boşsa `icerik/duyurular`
/// - `events`  ← `programlar?tip=ETKINLIK&sadeceKayitAcik=true` (en yakın [eventCount])
/// - `nearby`  ← `tesisler` (ilk kayıt; mesafe bilinmiyor)
/// Cüzdan / görev / lig / hikâye / fırsat / kısayol canlıda yok → boş; ekran boş blokları çizmez.
/// Tüm canlı bloklar boşsa ekran "henüz içerik yok" kartı gösterir. Hiçbir canlı çağrı yanıt
/// vermezse (ör. çevrimdışı) ilk hata döner → hata / çevrimdışı durumu.
class LiveHomeService extends HomeService {
  /// [currentUser]: girişli kişi (misafirde null). [unreadCount]: okunmamış bildirim sayısı (misafirde çağrılmaz).
  LiveHomeService(super.live, {SessionUser? Function()? currentUser, Future<int> Function()? unreadCount})
      : _live = live,
        _currentUser = currentUser ?? _guest,
        _unreadCount = unreadCount ?? _zero;

  /// DI kurulumu: oturum + bildirim servisi.
  factory LiveHomeService.withSession(DioClient live, {required SessionController session, required NotificationService notifications}) =>
      LiveHomeService(
        live,
        currentUser: () => session.isAuthenticated ? session.user : null,
        unreadCount: () async => (await notifications.list()).dataOrNull?.where((n) => n.unread).length ?? 0,
      );

  static SessionUser? _guest() => null;
  static Future<int> _zero() async => 0;

  final DioClient _live;
  final SessionUser? Function() _currentUser;
  final Future<int> Function() _unreadCount;

  static const eventCount = 4;
  static const nearbyCount = 5;
  static const announcementLimit = 5;

  /// Canlı API'den gelen bloklar.
  static const liveBlocks = {'banners', 'events', 'nearby'};

  @override
  Future<ApiResult<HomeFeed>> home() async {
    final (banners, events, nearby, shortcuts, unread) = await (_banners(), _events(), _nearby(), _shortcuts(), _unread()).wait;
    final failures = [banners.$2, events.$2, nearby.$2, shortcuts.$2].nonNulls.toList();
    if (failures.length == 4) return Failure(failures.first);
    final u = _currentUser();
    return Success(
      HomeFeed(
        user: u == null ? null : HomeUser(firstName: u.firstName, lastName: u.lastName),
        unreadCount: unread,
        blocks: const [],
        banners: banners.$1,
        shortcuts: shortcuts.$1,
        events: events.$1,
        nearby: nearby.$1,
      ),
    );
  }

  Future<int> _unread() => _currentUser() == null ? Future.value(0) : _unreadCount();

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

  /// Kısayollar = canlı spor dalları (`spor-dallari`, aktif olanlar): yüzme → havuzlar, diğerleri → spor okulları.
  Future<(List<HomeShortcut>, AppException?)> _shortcuts() async {
    final r = await _live.get(
      LiveEndpoints.sportBranches,
      parse: (d) => Json.list(d, (j) => j).where((j) => j['aktifMi'] != false).toList(),
      cacheKey: 'home.sporDallari',
    );
    final rows = r.dataOrNull ?? const <Map<String, dynamic>>[];
    return ([for (final (i, j) in rows.indexed) HomeContentMappers.branchShortcut(j, tone: i % 4 + 1)], r.errorOrNull);
  }

  Future<(HomeNearby?, AppException?)> _nearby() async {
    final r = await _live.get(
      LiveEndpoints.facilities,
      query: const {'sayfa': 1, 'boyut': nearbyCount},
      parse: (d) => Json.list(d, (j) => j),
      cacheKey: 'home.nearby',
    );
    return (PlaceMappers.nearby(r.dataOrNull ?? const []), r.errorOrNull);
  }
}
