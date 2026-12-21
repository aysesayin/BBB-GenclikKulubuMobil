import '../../../../core/base/base_view_model.dart';
import '../../../../data/repositories/training_repository.dart';

/// Profil menüsündeki "Aidatlarım" satırı: yalnız sporcu kaydı olana görünür (kendisi ya da çocuğu). Uç hata verirse
/// satır çizilmez.
class DuesEntryViewModel extends BaseViewModel {
  DuesEntryViewModel(this._repo);

  final TrainingRepository _repo;

  bool _visible = false, _hasDebt = false;
  bool get visible => _visible;

  /// Ödenmemiş ayı olan sporcu var ("Borç var" etiketi).
  bool get hasDebt => _hasDebt;

  Future<void> load() async {
    final athletes = (await _repo.dues()).dataOrNull ?? const [];
    if (isDisposed || athletes.isEmpty) return;
    _visible = true;
    _hasDebt = athletes.any((a) => a.debt > 0);
    notify();
  }
}
