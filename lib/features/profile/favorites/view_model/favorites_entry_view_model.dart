import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/repositories/favorite_repository.dart';

/// Profil menüsündeki "Favorilerim" satırı: liste okunabiliyorsa görünür (boş liste de sayılır; sayfa boş durumu
/// gösterir). Uç hata verirse satır çizilmez ("Yakında" yok).
class FavoritesEntryViewModel extends BaseViewModel {
  FavoritesEntryViewModel(this._repo);

  final FavoriteRepository _repo;

  bool _visible = false;
  bool get visible => _visible;

  Future<void> load() async {
    final result = await _repo.mine();
    if (isDisposed) return;
    final visible = result is Success;
    if (visible == _visible) return;
    _visible = visible;
    notify();
  }
}
