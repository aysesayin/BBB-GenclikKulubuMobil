import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/map/map_pin.dart';
import '../map_service.dart';
import 'mappers/catalog_mappers.dart';
import 'mappers/content_mappers.dart';
import 'mappers/opportunity_mappers.dart';
import 'mappers/place_mappers.dart';

/// Harita (canlı): "Yerler" katmanı `tesisler`'in koordinatlı kayıtlarından (koordinat panelde "Konumu al" ile girilir);
/// ikon, renk ve çipler tesis kategorilerinden (`kategoriler[]`: Gençlik, Spor, Tiyatro…).
/// "Etkinlikler": etkinliğin kendi konumu yok → bitmemiş etkinlik, tesisinin (`tesisSlug`) koordinatına iğnelenir;
/// kategori süzgeci etkinlik kategorilerinden.
/// "Fırsatlar": liste (`firsatlar`) konum taşımaz → her fırsatın detayındaki şubeler (`subeler[].enlem/boylam`) iğne
/// olur; koordinatlı şubesi olmayan (çevrimiçi) fırsat haritada yoktur. Detaylar kamera her durduğunda yeniden
/// istenmesin diye katman sonucu [opportunityTtl] boyunca bellekte tutulur.
class LiveMapService extends MapService {
  LiveMapService(super.live, {DateTime Function()? now}) : _live = live, _now = now ?? DateTime.now;

  final DioClient _live;
  final DateTime Function() _now;

  static const pageSize = 100;

  /// Haritada en çok bu kadar fırsatın şubesine bakılır (her biri ayrı detay isteği).
  static const opportunityLimit = 50;
  static const opportunityTtl = Duration(minutes: 5);

  /// Fırsat detaylarından aynı anda en çok bu kadarı istenir (tarayıcıların sunucu başına bağlantı sınırı kadar).
  static const detailConcurrency = 6;

  (DateTime, MapPinsData)? _opportunityMemo;

  @override
  Future<ApiResult<MapPinsData>> pins({required MapLayer layer, String? categoryId, MapBounds? bounds}) async => switch (layer) {
    MapLayer.places => _places(),
    MapLayer.events => _events(),
    MapLayer.opportunities => _opportunities(),
  };

  /// Çiplerin sırası ve adı `tesis-kategorileri`nden (panel sırası, istenen dilde); o uç düşerse tesislerdeki
  /// kategorilerden türetilen eski sıra kalır.
  Future<ApiResult<MapPinsData>> _places() async {
    final (pins, categories) = await (
      _live.get(
        LiveEndpoints.facilities,
        query: const {'sayfa': 1, 'boyut': pageSize},
        parse: (d) => PlaceMappers.facilityPins(Json.list(d, (j) => j)),
        cacheKey: 'map.places',
      ),
      _live.get(
        LiveEndpoints.facilityCategories,
        parse: (d) => CatalogMappers.facilityCategories(Json.list(d, (j) => j)),
        cacheKey: 'map.facilityCategories',
      ),
    ).wait;
    final panel = categories.dataOrNull ?? const <(String, String)>[];
    return pins.map((data) => data.copyWith(categories: CatalogMappers.orderChips(data.categories, panel)));
  }

  Future<ApiResult<MapPinsData>> _opportunities() async {
    if (_opportunityMemo case (final at, final data) when _now().difference(at) < opportunityTtl) return Success(data);
    final list = await _live.get(
      LiveEndpoints.opportunities,
      query: const {'siralama': 'ONERILEN', 'sayfa': 1, 'boyut': opportunityLimit},
      parse: (d) => Json.list(d, (j) => j),
      cacheKey: 'map.opportunities',
    );
    if (list case Failure(:final error)) return Failure(error);
    final rows = list.dataOrNull!;
    // Detayı açılamayan fırsat atlanır (katmanın geri kalanı yine çizilir). Detaylar en çok [detailConcurrency]
    // istek aynı anda: 50 isteği birden açmak düşük donanımlı telefonda onlarca TLS bağlantısı kurar, kişinin o sırada
    // açtığı ekranın isteği de bunların arasında beklerdi. Sıra listedeki sıradır.
    final ids = [for (final j in rows) if (ContentMappers.str(j['id']) case final id when id.isNotEmpty) id];
    final details = List<Map<String, dynamic>?>.filled(ids.length, null);
    var next = 0;
    Future<void> worker() async {
      while (next < ids.length) {
        final i = next++;
        final res = await _live.get(
          LiveEndpoints.opportunity(ids[i]),
          parse: Json.map,
          cacheKey: 'map.opportunity.${ids[i]}',
          cacheQuery: const {},
        );
        details[i] = res.dataOrNull;
      }
    }

    await Future.wait([for (var w = 0; w < detailConcurrency && w < ids.length; w++) worker()]);
    final data = OpportunityMappers.mapPins(details.nonNulls.toList());
    final fromCache = (list as Success).fromCache;
    if (!fromCache) _opportunityMemo = (_now(), data);
    return Success(data, fromCache: fromCache);
  }

  Future<ApiResult<MapPinsData>> _events() async {
    final (programs, facilities) = await (
      _live.get(
        LiveEndpoints.programs,
        query: const {'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': pageSize},
        parse: (d) => Json.list(d, (j) => j).where(ContentMappers.isEventProgram).toList(),
        cacheKey: 'map.events',
      ),
      _live.get(LiveEndpoints.facilities, query: const {'sayfa': 1, 'boyut': pageSize}, parse: (d) => Json.list(d, (j) => j), cacheKey: 'map.places'),
    ).wait;
    if (programs case Failure(:final error)) return Failure(error);
    if (facilities case Failure(:final error)) return Failure(error);
    return Success(
      PlaceMappers.eventPins(programs.dataOrNull!, facilities.dataOrNull!, today: _now()),
      fromCache: (programs as Success).fromCache || (facilities as Success).fromCache,
    );
  }
}
