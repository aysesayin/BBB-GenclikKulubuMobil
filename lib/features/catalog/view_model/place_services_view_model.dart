import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/place_repository.dart';

/// Yer / tesis detayındaki "Hizmetler" bölümü (`tesisler/{id}/hizmetler`). Boş ya da hata → bölüm çizilmez.
class PlaceServicesViewModel extends LoadableViewModel<List<PlaceOffering>> {
  PlaceServicesViewModel(this._repo, this.placeId);

  final PlaceRepository _repo;
  final String placeId;

  @override
  Object? get memoKey => placeId;

  @override
  Future<ApiResult<List<PlaceOffering>>> fetch() => _repo.services(placeId);

  @override
  bool isEmpty(List<PlaceOffering> data) => data.isEmpty;

  List<PlaceOffering> get items => state.dataOrNull ?? const [];
}
