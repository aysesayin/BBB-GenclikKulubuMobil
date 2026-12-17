import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/map/map_pin.dart';
import '../map_service.dart';
import 'mappers/catalog_mappers.dart';
import 'mappers/content_mappers.dart';
import 'mappers/place_mappers.dart';

/// Harita (canlı): "Yerler" katmanı `tesisler`'in koordinatlı kayıtlarından (koordinat panelde "Konumu al" ile girilir);
/// ikon, renk ve çipler tesis kategorilerinden (`kategoriler[]`: Gençlik, Spor, Tiyatro…).
/// "Etkinlikler": etkinliğin kendi konumu yok → bitmemiş etkinlik, tesisinin (`tesisSlug`) koordinatına iğnelenir;
/// kategori süzgeci etkinlik kategorilerinden.
/// Fırsatlar haritada yok: bir fırsatın birden çok şubesi (konumu) olabilir; fırsatlar listede ve detayda.
class LiveMapService extends MapService {
  LiveMapService(super.live, {DateTime Function()? now}) : _live = live, _now = now ?? DateTime.now;

  final DioClient _live;
  final DateTime Function() _now;

  static const pageSize = 100;

  @override
  Future<ApiResult<MapPinsData>> pins({required MapLayer layer, String? categoryId, MapBounds? bounds}) async => switch (layer) {
    MapLayer.places => _places(),
    MapLayer.events => _events(),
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
