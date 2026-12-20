import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/favorite.dart';
import '../favorite_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/favorite_mappers.dart';

/// Canlı favoriler (web `hesabim/favoriler`):
/// - `GET favorilerim` → `FavoriOzeti[] {id, hedefTipi, hedefId, olusturmaTarihi, hedefAdi, hedefYolu}`
/// - `POST favori {hedefTipi, hedefId}` → aç/kapa, `FavoriSonucu {basarili, favoride, hataKodu, mesaj}`; ayrı silme yok,
///   son durum yanıttan okunur.
class LiveFavoriteService extends FavoriteService {
  LiveFavoriteService(super.live) : _live = live;

  final DioClient _live;

  @override
  Future<ApiResult<List<FavoriteItem>>> mine() => _live.get(
    LiveEndpoints.favorites,
    parse: (d) => Json.list(d, FavoriteMappers.item),
    cacheKey: 'favorites.mine',
  );

  /// `GET favorilerim?hedefTipi=` → hedef kimlikleri. Yayından kalkan hedef de listededir (`yayindaMi: false`):
  /// aç/kapa öncesi "zaten favoride mi" sorusunun tek güvenilir yanıtı (fırsat listesi yalnız görünür fırsatları verir).
  @override
  Future<ApiResult<Set<String>>> targetIds(String type) => _live.get(
    LiveEndpoints.favorites,
    query: {'hedefTipi': type},
    parse: (d) => {
      for (final j in Json.list(d, (j) => j))
        if (ContentMappers.str(j['hedefId']).trim() case final id when id.isNotEmpty) id,
    },
  );

  @override
  Future<ApiResult<bool>> toggle(String type, String targetId) async {
    final r = await _live.post(
      LiveEndpoints.favoriteToggle,
      body: {'hedefTipi': type, 'hedefId': targetId},
      parse: Json.map,
    );
    return switch (r) {
      Success(:final data) when data['basarili'] == false =>
        Failure(ConflictException(serverMessage: data['mesaj'] as String?, code: data['hataKodu'] as String?)),
      Success(:final data) => Success(data['favoride'] == true),
      Failure(:final error) => Failure(error),
    };
  }
}
