import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/catalog_repository.dart';

/// Eğitmen kartı (`egitmenler/{id}`; pasif profil 404 → "gösterilemiyor").
class TrainerViewModel extends LoadableViewModel<TrainerProfile> {
  TrainerViewModel(this._repo, this.trainerId);

  final CatalogRepository _repo;
  final String trainerId;

  @override
  Object? get memoKey => trainerId;

  @override
  Future<ApiResult<TrainerProfile>> fetch() => _repo.trainer(trainerId);
}
