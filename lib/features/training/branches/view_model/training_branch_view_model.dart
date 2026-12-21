import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/training/training_branch.dart';
import '../../../../data/repositories/training_repository.dart';

/// Branş sayfası (web `/branslar/{slug}`).
class TrainingBranchViewModel extends LoadableViewModel<TrainingBranchDetail> {
  TrainingBranchViewModel(this._repo, this.slug);

  final TrainingRepository _repo;
  final String slug;

  @override
  Object? get memoKey => slug;

  @override
  Future<ApiResult<TrainingBranchDetail>> fetch() => _repo.branch(slug);
}
