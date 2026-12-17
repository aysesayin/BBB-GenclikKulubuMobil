import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/catalog/catalog.dart';
import '../../models/places/place.dart';
import '../place_service.dart';
import 'live_home_service.dart';
import 'mappers/catalog_mappers.dart';
import 'mappers/content_mappers.dart';
import 'mappers/place_mappers.dart';

/// Canlı API yerler = tesisler. Kimlik **slug**'dır (`GET tesisler/{slug}`).
/// Yakınımda: backend'de yakınlık ucu yok (`tesisler/yakinimda` hiç yazılmadı) → tüm liste çekilir, mesafe istemcide
/// haversine ile hesaplanır. Hizmetler: `GET tesisler/{id}/hizmetler` (tesiste işaretli kategoriler, açıklama ve
/// program bağlantısıyla; GUID ister, slug → GUID eşlemesi detay yanıtından).
///
/// Favori: `GET favorilerim?hedefTipi=TESIS` (detayda, yalnız girişliyken) ve `POST favori {hedefTipi, hedefId}`
/// (aç/kapa → `FavoriSonucu {basarili, favoride, hataKodu, mesaj}`). Favori ucu tesis **GUID**'i ister; slug → GUID
/// eşlemesi detay yanıtından tutulur.
class LivePlaceService extends PlaceService {
  LivePlaceService(super.live, {bool Function()? isAuthenticated, DateTime Function()? now})
      : _live = live,
        _isAuthenticated = isAuthenticated ?? _no,
        _now = now ?? DateTime.now;

  static bool _no() => false;

  final DioClient _live;
  final bool Function() _isAuthenticated;
  final DateTime Function() _now;
  final _guidBySlug = <String, String>{};

  static const pageSize = 100;

  /// "Burada yapabileceklerin" bölümündeki en çok etkinlik satırı.
  static const eventActionLimit = 5;

  /// Canlı `FavoriHedefTipi`.
  static const favoriteType = 'TESIS';

  @override
  Future<ApiResult<PlaceDetail>> detail(String id) async {
    // GUID biliniyorsa (önceki açılış, GUID'li rota ya da saklı tesis listesi) favori ve etkinlikler detayı beklemez,
    // onunla aynı anda istenir: iki tur yerine tek tur.
    final known = _knownGuid(id);
    final early = known == null ? null : _extras(known);
    final r = await _live.get(LiveEndpoints.facility(id), parse: Json.map, cacheKey: 'place.$id');
    if (r case Failure(:final error, :final cached)) {
      return Failure(error, cached: cached == null ? null : PlaceMappers.detail(cached));
    }
    final j = r.dataOrNull!;
    final guid = '${j['id'] ?? ''}';
    final detail = PlaceMappers.detail(j);
    // Rota kimliği GUID olsa da ekran slug'la (`detail.id`) sorar; ikisi de eşlenir.
    if (guid.isNotEmpty) _guidBySlug..[id] = guid..[detail.id] = guid;
    final (fav, events) = await (early != null && guid == known ? early : _extras(guid));
    return Success(detail.copyWith(favorite: fav, actions: [...detail.actions, ...events]), fromCache: (r as Success).fromCache);
  }

  /// Favori mi + tesisteki yaklaşan etkinlik satırları (ikisi aynı anda).
  Future<(bool, List<PlaceAction>)> _extras(String guid) => (
    guid.isEmpty || !_isAuthenticated() ? Future.value(false) : _isFavorite(guid),
    guid.isEmpty ? Future.value(const <PlaceAction>[]) : _eventActions(guid),
  ).wait;

  /// Ağa çıkmadan bilinen GUID: önceki açılış, GUID'li rota ya da diskte saklı tesis listesi (Keşfet / Yakınımda).
  String? _knownGuid(String id) {
    if (_guidBySlug[id] case final guid?) return guid;
    if (CatalogMappers.isGuid(id)) return id;
    for (final (key, size) in const [('places.all', pageSize), ('home.nearby', LiveHomeService.facilityPageSize)]) {
      final rows = _live.cached(key, parse: (d) => Json.list(d, (j) => j), query: {'sayfa': 1, 'boyut': size});
      for (final j in rows ?? const <Map<String, dynamic>>[]) {
        final guid = '${j['id'] ?? ''}';
        if (guid.isNotEmpty && PlaceMappers.id(j) == id) return _guidBySlug[id] = guid;
      }
    }
    return null;
  }

  /// Tesisteki yaklaşan etkinlikler "Burada yapabileceklerin" satırı olur (`programlar?tesisId=&tip=ETKINLIK`).
  /// Check-in ve görev (BUAN) canlıda yok. Liste alınamazsa satır çıkmaz, detay yine açılır.
  Future<List<PlaceAction>> _eventActions(String guid) async {
    final r = await _live.get(
      LiveEndpoints.programs,
      query: {'tesisId': guid, 'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': pageSize},
      parse: (d) => PlaceMappers.eventActions(Json.list(d, (j) => j), today: _now(), limit: eventActionLimit),
    );
    return r.dataOrNull ?? const [];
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
  Future<ApiResult<List<PlaceSummary>>> nearby({required double lat, required double lng}) => _live.get(
    LiveEndpoints.facilities,
    query: const {'sayfa': 1, 'boyut': pageSize},
    parse: (d) => PlaceMappers.nearbyByHaversine(Json.list(d, (j) => j), lat: lat, lng: lng),
    cacheKey: 'places.all',
  );

  /// Tüm tesis listesindeki kapak (`kapak.medyaId`, 800 px): Yakınımdaki ile aynı istek ve önbellek. Liste bir kez
  /// saklandıysa ağa çıkılmaz (tesis fotoğrafı seyrek değişir). [id] slug ya da GUID.
  @override
  Future<ApiResult<String?>> photo(String id) async {
    const query = {'sayfa': 1, 'boyut': pageSize};
    final saved = _live.cached('places.all', parse: (d) => Json.list(d, (j) => j), query: query);
    if (saved != null) return Success(_photoIn(saved, id));
    return _live.get(
      LiveEndpoints.facilities,
      query: query,
      parse: (d) => _photoIn(Json.list(d, (j) => j), id),
      cacheKey: 'places.all',
    );
  }

  static String? _photoIn(List<Map<String, dynamic>> rows, String id) {
    for (final j in rows) {
      if (PlaceMappers.id(j) == id || '${j['id']}' == id) return PlaceMappers.summary(j).imageUrl;
    }
    return null;
  }

  /// Tesisin hizmetleri (detay açıldıktan sonra çağrılır; GUID detaydan). GUID bilinmiyorsa boş liste.
  @override
  Future<ApiResult<List<PlaceOffering>>> services(String id) async {
    final guid = _guidBySlug[id] ?? (CatalogMappers.isGuid(id) ? id : null);
    if (guid == null) return const Success(<PlaceOffering>[]);
    return _live.get(
      LiveEndpoints.facilityServices(guid),
      parse: (d) => Json.list(d, CatalogMappers.offering),
      cacheKey: 'place.$id.services',
    );
  }
}
