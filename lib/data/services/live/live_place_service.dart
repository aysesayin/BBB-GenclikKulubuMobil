import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/places/place.dart';
import '../place_service.dart';
import 'mappers/place_mappers.dart';

/// Canlı API yerler = tesisler. Kimlik **slug**'dır (`GET tesisler/{slug}`).
/// Sunucuda yakınlık ucu yok → tüm liste çekilir, mesafe istemcide hesaplanır.
class LivePlaceService extends PlaceService {
  LivePlaceService(super.live) : _live = live;

  final DioClient _live;

  static const pageSize = 100;

  @override
  Future<ApiResult<PlaceDetail>> detail(String id) =>
      _live.get(LiveEndpoints.facility(id), parse: (d) => PlaceMappers.detail(Json.map(d)), cacheKey: 'place.$id');

  @override
  Future<ApiResult<List<PlaceSummary>>> nearby({required double lat, required double lng}) => _live.get(
    LiveEndpoints.facilities,
    query: const {'sayfa': 1, 'boyut': pageSize},
    parse: (d) =>
        Json.list(d, (j) => j)
            .where(PlaceMappers.hasCoordinates)
            .map(
              (j) => PlaceMappers.summary(
                j,
                distanceMeters: PlaceMappers.distanceMeters(lat, lng, (j['enlem'] as num).toDouble(), (j['boylam'] as num).toDouble()),
              ),
            )
            .toList()
          ..sort((a, b) => (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0)),
    cacheKey: 'places.nearby',
  );
}
