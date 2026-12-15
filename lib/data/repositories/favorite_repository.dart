import '../../core/network/api_result.dart';
import '../models/profile/favorite.dart';
import '../services/favorite_service.dart';

/// Profil › Favorilerim: liste ve aç/kapa.
abstract interface class FavoriteRepository {
  Future<ApiResult<List<FavoriteItem>>> mine();

  /// [item]'ın hedefini favoriye ekler ya da çıkarır → yeni durum (true = favoride).
  Future<ApiResult<bool>> toggle(FavoriteItem item);
}

class FavoriteRepositoryImpl implements FavoriteRepository {
  FavoriteRepositoryImpl(this._service);

  final FavoriteService _service;

  @override
  Future<ApiResult<List<FavoriteItem>>> mine() => _service.mine();

  @override
  Future<ApiResult<bool>> toggle(FavoriteItem item) => _service.toggle(item.type, item.targetId);
}
