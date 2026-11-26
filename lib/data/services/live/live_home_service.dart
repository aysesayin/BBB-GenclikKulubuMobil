import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/home/home_feed.dart';
import '../../models/home/home_items.dart';
import '../home_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/place_mappers.dart';

/// Keşfet akışı — **karma**: canlı API'de cüzdan / görev / lig / hikâye / fırsat yok,
/// bu bloklar mock `GET /home`'dan (demo) gelir; üzerine canlı veri bindirilir:
/// - `banners` ← `icerik/anasayfa` blokları, boşsa `icerik/duyurular`
/// - `events`  ← `programlar?tip=ETKINLIK&sadeceKayitAcik=true` (en yakın [eventCount])
/// - `nearby`  ← `tesisler` (ilk kayıt; mesafe bilinmiyor)
/// Canlı çağrı başarısızsa ilgili blok boş kalır (akış mock'tan yine döner).
class LiveHomeService extends HomeService {
  LiveHomeService(this._live, DioClient mock) : super(mock);

  final DioClient _live;

  static const eventCount = 4;
  static const nearbyCount = 5;
  static const announcementLimit = 5;

  /// Mock'tan (demo) gelen bloklar — rapor ve ekran rozeti için.
  static const demoBlocks = {'stories', 'tasks', 'shortcuts', 'deals', 'league'};
  static const liveBlocks = {'banners', 'events', 'nearby'};

  @override
  Future<ApiResult<HomeFeed>> home() async {
    final base = await super.home();
    if (base is! Success<HomeFeed>) return base;

    final results = await Future.wait([_banners(), _events(), _nearby()]);
    return Success(
      base.data.copyWith(banners: results[0] as List<HomeBanner>, events: results[1] as List<HomeEvent>, nearby: results[2] as HomeNearby?),
      meta: base.meta,
      fromCache: base.fromCache,
    );
  }

  Future<List<HomeBanner>> _banners() async {
    final page = await _live.get(LiveEndpoints.homeContent, parse: Json.map, cacheKey: 'home.anasayfa');
    final fromPage = page.dataOrNull == null ? const <HomeBanner>[] : HomeContentMappers.bannersFromPage(page.dataOrNull!);
    if (fromPage.isNotEmpty) return fromPage;
    final ann = await _live.get(
      LiveEndpoints.announcements,
      query: const {'limit': announcementLimit},
      parse: (d) => Json.list(d, HomeContentMappers.announcement),
      cacheKey: 'home.duyurular',
    );
    return ann.dataOrNull ?? const [];
  }

  Future<List<HomeEvent>> _events() async {
    final r = await _live.get(
      LiveEndpoints.programs,
      query: const {'tip': ContentMappers.eventCategoryType, 'sadeceKayitAcik': true, 'sayfa': 1, 'boyut': 50},
      parse: (d) => Json.list(d, ContentMappers.homeEvent),
      cacheKey: 'home.events',
    );
    final items = [...?r.dataOrNull]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return items.take(eventCount).toList();
  }

  Future<HomeNearby?> _nearby() async {
    final r = await _live.get(
      LiveEndpoints.facilities,
      query: const {'sayfa': 1, 'boyut': nearbyCount},
      parse: (d) => Json.list(d, (j) => j),
      cacheKey: 'home.nearby',
    );
    return PlaceMappers.nearby(r.dataOrNull ?? const []);
  }
}
