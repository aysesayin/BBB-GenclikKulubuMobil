import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/profile/favorite.dart';

/// Uzak veri kaynağı: Profil › Favorilerim.
///
/// Mock sözleşmesinde liste `GET /users/me/favorites`; aç/kapa ucu yok → bu oturumda istemcide çevrilir (kaldırılan
/// kayıt sonraki okumada da listede görünmez, geri alınca döner).
class FavoriteService {
  FavoriteService(this._client);

  final DioClient _client;
  final _removed = <String>{};

  static String _key(String type, String targetId) => '$type:$targetId';

  Future<ApiResult<List<FavoriteItem>>> mine() => _client.get(
    ApiEndpoints.favorites,
    parse: (d) => [
      for (final f in Json.list(d, FavoriteItem.fromJson))
        if (!_removed.contains(_key(f.type, f.targetId))) f,
    ],
  );

  /// [type] türündeki favorilerin hedef kimlikleri (yayından kalkanlar dahil); önbelleksiz, her çağrı ağa çıkar.
  Future<ApiResult<Set<String>>> targetIds(String type) async =>
      (await mine()).map((all) => {for (final f in all) if (f.type == type) f.targetId});

  /// Favoriye ekler ya da çıkarır → yeni durum (true = favoride).
  Future<ApiResult<bool>> toggle(String type, String targetId) async {
    final key = _key(type, targetId);
    if (_removed.remove(key)) return const Success(true);
    _removed.add(key);
    return const Success(false);
  }
}
