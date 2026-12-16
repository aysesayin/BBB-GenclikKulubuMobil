import '../../core/network/api_result.dart';
import '../models/catalog/catalog.dart';
import '../models/places/place.dart';
import '../services/place_service.dart';

abstract interface class PlaceRepository {
  Future<ApiResult<PlaceDetail>> detail(String id);

  /// Favori durumunu çevirir → yeni durum (true = favoride).
  Future<ApiResult<bool>> toggleFavorite(String id, {required bool current});
  Future<ApiResult<List<PlaceSummary>>> nearby({required double lat, required double lng});

  /// Tesisin küçük kart fotoğrafı (program sayfasının üst görseli); fotoğrafı yoksa null.
  Future<ApiResult<String?>> photo(String id);

  /// Tesisin hizmetleri (detay yüklendikten sonra; mock'ta boş).
  Future<ApiResult<List<PlaceOffering>>> services(String id);
}

class PlaceRepositoryImpl implements PlaceRepository {
  PlaceRepositoryImpl(this._service);

  final PlaceService _service;

  @override
  Future<ApiResult<PlaceDetail>> detail(String id) => _service.detail(id);

  @override
  Future<ApiResult<bool>> toggleFavorite(String id, {required bool current}) => _service.toggleFavorite(id, current: current);

  @override
  Future<ApiResult<List<PlaceSummary>>> nearby({required double lat, required double lng}) =>
      _service.nearby(lat: lat, lng: lng);

  @override
  Future<ApiResult<String?>> photo(String id) => _service.photo(id);

  @override
  Future<ApiResult<List<PlaceOffering>>> services(String id) => _service.services(id);
}
