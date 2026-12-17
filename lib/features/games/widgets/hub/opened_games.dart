import '../../../../core/storage/cache_store.dart';

/// Listeden açılan oyunlar: açılan yeni oyunun "Yeni" rozeti bir daha çıkmaz (günlük bulmaca ertesi gün yeniden
/// "oynanmamış" görünse de). Cihazda, `user.` önekli: çıkışta silinir.
class OpenedGames {
  OpenedGames(this._store);

  final CacheStore _store;

  static const key = 'user.game.hub.opened';

  bool contains(String gameId) => _store.readList(key).contains(gameId);

  Future<void> add(String gameId) async {
    final ids = _store.readList(key);
    if (ids.contains(gameId)) return;
    await _store.writeList(key, [...ids, gameId]);
  }
}
