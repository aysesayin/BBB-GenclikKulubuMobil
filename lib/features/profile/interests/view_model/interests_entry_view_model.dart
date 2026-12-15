import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/repositories/interests_repository.dart';

/// Profil menüsündeki "İlgi alanlarım" satırı: hesaptaki seçim okunabiliyorsa görünür. Canlıda uç sunucuya kurulmadan
/// (`profil/ilgi-alanlari`) istek hata verir; satır o zaman çizilmez ("Yakında" yok, 11 Ara kararı).
class InterestsEntryViewModel extends BaseViewModel {
  InterestsEntryViewModel(this._repo);

  final InterestsRepository _repo;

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
