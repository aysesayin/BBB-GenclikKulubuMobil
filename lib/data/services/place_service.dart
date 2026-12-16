import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/catalog/catalog.dart';
import '../models/places/place.dart';

/// Uzak veri kaynağı: yer / tesis detayı ve yakındaki yerler (G3–G4).
class PlaceService {
  PlaceService(this._client);

  final DioClient _client;

  Future<ApiResult<PlaceDetail>> detail(String id) => _client.get(
        ApiEndpoints.placeDetail(id),
        parse: (d) => PlaceDetail.fromJson(Json.map(d)),
        cacheKey: 'place.$id',
      );

  /// Yeri favoriye ekler / çıkarır → yeni durum (true = favoride).
  /// Mock sözleşmesinde yer favorisi ucu yok → yalnız istemcide çevrilir.
  Future<ApiResult<bool>> toggleFavorite(String id, {required bool current}) async => Success(!current);

  Future<ApiResult<List<PlaceSummary>>> nearby({required double lat, required double lng}) => _client.get(
        ApiEndpoints.placesNearby,
        query: {'lat': lat.toStringAsFixed(5), 'lng': lng.toStringAsFixed(5)},
        parse: (d) => Json.list(d, PlaceSummary.fromJson),
      );

  /// Tesisin küçük kart fotoğrafı (program sayfasının üst görselindeki tesis kartı); fotoğrafı yoksa null.
  /// Mock'ta detayın ilk galeri görseli.
  Future<ApiResult<String?>> photo(String id) async => switch (await detail(id)) {
        Success(:final data) => Success(data.gallery.map((g) => g.url).nonNulls.firstOrNull),
        Failure(:final error) => Failure(error),
      };

  /// Mock sözleşmesinde hizmet ucu yok: bölüm çizilmez (detaydaki `amenities` kalır).
  Future<ApiResult<List<PlaceOffering>>> services(String id) async => const Success(<PlaceOffering>[]);
}
