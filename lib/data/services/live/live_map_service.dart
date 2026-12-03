import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/map/map_pin.dart';
import '../map_service.dart';
import 'mappers/place_mappers.dart';

/// Harita (canlı): "Yerler" katmanı `tesisler`'in koordinatlı kayıtlarından (koordinat panelde "Konumu al" ile girilir).
/// Etkinlik ve fırsat katmanlarının konum verisi canlıda yok → boş katman ("burada yer yok" metni).
class LiveMapService extends MapService {
  LiveMapService(super.live) : _live = live;

  final DioClient _live;

  static const pageSize = 100;

  @override
  Future<ApiResult<MapPinsData>> pins({required MapLayer layer, String? categoryId, MapBounds? bounds}) async {
    if (layer != MapLayer.places) return const Success(MapPinsData());
    return _live.get(
      LiveEndpoints.facilities,
      query: const {'sayfa': 1, 'boyut': pageSize},
      parse: (d) => MapPinsData(pins: [for (final j in Json.list(d, (j) => j)) ?PlaceMappers.mapPin(j)]),
      cacheKey: 'map.places',
    );
  }
}
