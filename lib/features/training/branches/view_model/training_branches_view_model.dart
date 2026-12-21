import '../../../../core/base/base_view_model.dart';
import '../../../../data/models/training/training_branch.dart';
import '../../../../data/repositories/training_repository.dart';

/// Spor Okulları'ndaki "Antrenman branşları" bölümü. Yayında branş yoksa ya da liste okunamazsa bölüm çizilmez.
class TrainingBranchesViewModel extends BaseViewModel {
  TrainingBranchesViewModel(this._repo);

  final TrainingRepository _repo;

  List<TrainingBranch> _branches = const [];
  List<TrainingBranch> get branches => _branches;

  Future<void> load() async {
    final result = await _repo.branches();
    if (isDisposed) return;
    _branches = result.dataOrNull ?? const [];
    notify();
  }
}
