import '../../../../core/base/base_view_model.dart';
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../data/models/training/training_approval.dart';
import '../../../../data/repositories/training_repository.dart';

/// Profil menüsündeki "Aidatlarım" satırı: yalnız sporcu kaydı ya da onay bekleyen kaydı olana görünür (kendisi ya da
/// çocuğu; site `AccountMenu` ile aynı). Uç hata verirse o liste boş sayılır; ikisi de boşsa satır çizilmez. Çocuk
/// oturumunda hiç yüklenmez (profil ekranı [ChildAccessPolicy] ile atlar).
class DuesEntryViewModel extends BaseViewModel {
  DuesEntryViewModel(this._repo);

  final TrainingRepository _repo;

  bool _visible = false, _hasDebt = false;
  int _pendingApprovals = 0;
  bool get visible => _visible;

  /// Ödenmemiş ayı olan sporcu var ("Borç var" etiketi).
  bool get hasDebt => _hasDebt;

  /// Onayınızı bekleyen kayıt sayısı (site menü rozetine eklenir).
  int get pendingApprovals => _pendingApprovals;

  Future<void> load() async {
    final (dues, approvals) = await (_repo.dues(), _repo.approvals()).wait;
    final athletes = dues.dataOrNull ?? const <AthleteDues>[];
    final pending = approvals.dataOrNull ?? const <TrainingApproval>[];
    if (isDisposed || (athletes.isEmpty && pending.isEmpty)) return;
    _visible = true;
    _hasDebt = athletes.any((a) => a.debt > 0);
    _pendingApprovals = pending.length;
    notify();
  }
}
