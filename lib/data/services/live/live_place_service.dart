import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/places/place.dart';
import '../place_service.dart';
import 'mappers/place_mappers.dart';

/// Canlı API yerler = tesisler. Kimlik **slug**'dır (`GET tesisler/{slug}`).
/// Yakınımda: `GET tesisler/yakinimda?enlem&boylam&yaricapKm` (`uzaklikMetre` sunucudan). Uç henüz yayında
/// değilse (404) tüm liste çekilir, mesafe istemcide haversine ile hesaplanır.
///
/// Favori: `GET favorilerim?hedefTipi=TESIS` (detayda, yalnız girişliyken) ve `POST favori {hedefTipi, hedefId}`
/// (aç/kapa → `FavoriSonucu {basarili, favoride, hataKodu, mesaj}`). Favori ucu tesis **GUID**'i ister; slug → GUID
/// eşlemesi detay yanıtından tutulur.
class LivePlaceService extends PlaceService {
  LivePlaceService(super.live, {bool Function()? isAuthenticated})
      : _live = live,
        _isAuthenticated = isAuthenticated ?? _no;

  static bool _no() => false;

  final DioClient _live;
  final bool Function() _isAuthenticated;
  final _guidBySlug = <String, String>{};

  static const pageSize = 100;

  /// Yakınımda yarıçapı (km).
  static const radiusKm = 25;

  /// Canlı `FavoriHedefTipi`.
  static const favoriteType = 'TESIS';

  @override
  Future<ApiResult<PlaceDetail>> detail(String id) async {
    final r = await _live.get(LiveEndpoints.facility(id), parse: Json.map, cacheKey: 'place.$id');
    if (r case Failure(:final error, :final cached)) {
      return Failure(error, cached: cached == null ? null : PlaceMappers.detail(cached));
    }
    final j = r.dataOrNull!;
    final guid = '${j['id'] ?? ''}';
    if (guid.isNotEmpty) _guidBySlug[id] = guid;
    final detail = PlaceMappers.detail(j);
    final fav = guid.isEmpty || !_isAuthenticated() ? false : await _isFavorite(guid);
    return Success(detail.copyWith(favorite: fav), fromCache: (r as Success).fromCache);
  }

  Future<bool> _isFavorite(String guid) async {
    final r = await _live.get(
      LiveEndpoints.favorites,
      query: const {'hedefTipi': favoriteType},
      parse: (d) => Json.list(d, (j) => '${j['hedefId']}'),
    );
    return r.dataOrNull?.contains(guid) ?? false;
  }

  @override
  Future<ApiResult<bool>> toggleFavorite(String id, {required bool current}) async {
    final guid = _guidBySlug[id];
    if (guid == null) return const Failure(NotFoundException());
    final r = await _live.post(
      LiveEndpoints.favoriteToggle,
      body: {'hedefTipi': favoriteType, 'hedefId': guid},
      parse: Json.map,
    );
    return switch (r) {
      Success(:final data) when data['basarili'] == false =>
        Failure(ConflictException(serverMessage: data['mesaj'] as String?, code: data['hataKodu'] as String?)),
      Success(:final data) => Success(data['favoride'] == true),
      Failure(:final error) => Failure(error),
    };
  }

  @override
  Future<ApiResult<List<PlaceSummary>>> nearby({required double lat, required double lng}) async {
    final r = await _live.get(
      LiveEndpoints.facilitiesNearby,
      query: {'enlem': lat, 'boylam': lng, 'yaricapKm': radiusKm, 'sayfa': 1, 'boyut': pageSize},
      parse: (d) => Json.list(d, PlaceMappers.nearbyItem),
      cacheKey: 'places.nearby',
    );
    if (r case Failure(error: NotFoundException())) return _nearbyByHaversine(lat: lat, lng: lng);
    return r;
  }

  Future<ApiResult<List<PlaceSummary>>> _nearbyByHaversine({required double lat, required double lng}) => _live.get(
    LiveEndpoints.facilities,
    query: const {'sayfa': 1, 'boyut': pageSize},
    parse: (d) => PlaceMappers.nearbyByHaversine(Json.list(d, (j) => j), lat: lat, lng: lng),
    cacheKey: 'places.all',
  );
}
