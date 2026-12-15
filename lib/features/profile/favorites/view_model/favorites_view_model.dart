import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/favorite.dart';
import '../../../../data/repositories/favorite_repository.dart';

/// Kaldırılan favori ve listedeki yeri: "Geri al" onu aynı yere koyar.
class RemovedFavorite {
  const RemovedFavorite(this.item, this.index);

  final FavoriteItem item;
  final int index;
}

/// Profil › Favorilerim (web `hesabim/favoriler`). Kaldırma sunucuda aç/kapa (`POST favori`); hemen yazılır,
/// "Geri al" aynı hedefi yeniden ekler.
class FavoritesViewModel extends LoadableViewModel<List<FavoriteItem>> {
  FavoritesViewModel(this._repo);

  final FavoriteRepository _repo;

  /// İşlemdeki favori kaydı (kaldırma ya da geri alma sürerken o satırın düğmesi kilitli).
  String? _busy;
  String? get busy => _busy;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<List<FavoriteItem>>> fetch() => _repo.mine();

  @override
  bool isEmpty(List<FavoriteItem> data) => data.isEmpty;

  List<FavoriteItem> get _items => state.dataOrNull ?? const [];

  /// Favoriden çıkarır. Başarıda satır listeden düşer ve geri alma bilgisi döner; hata [AppException] olarak döner.
  /// Sunucu hedefi hâlâ favoride sayarsa (başka cihazda çıkarılmış, aç/kapa yeniden eklemiş) liste tazelenir.
  Future<(RemovedFavorite?, AppException?)> remove(FavoriteItem item) async {
    if (_busy != null) return (null, null);
    final index = _items.indexWhere((f) => f.id == item.id);
    if (index < 0) return (null, null);
    _busy = item.id;
    notify();
    final r = await _repo.toggle(item);
    if (isDisposed) return (null, null);
    _busy = null;
    switch (r) {
      case Success(data: false):
        final left = [..._items]..removeWhere((f) => f.id == item.id);
        state = left.isEmpty ? const ViewEmpty() : ViewSuccess(left);
        return (RemovedFavorite(item, index), null);
      case Success():
        await load();
        return (null, null);
      case Failure(:final error):
        notify();
        return (null, error);
    }
  }

  /// "Geri al": hedefi yeniden favoriye ekler ve satırı eski yerine koyar. Ekran kapandıysa da sunucuya yazılır.
  Future<AppException?> undo(RemovedFavorite removed) async {
    final r = await _repo.toggle(removed.item);
    if (isDisposed) return null;
    switch (r) {
      case Success(data: true):
        final items = [..._items];
        if (items.any((f) => f.id == removed.item.id)) return null;
        items.insert(removed.index.clamp(0, items.length), removed.item);
        state = ViewSuccess(items);
        return null;
      case Success():
        await load();
        return null;
      case Failure(:final error):
        return error;
    }
  }
}
