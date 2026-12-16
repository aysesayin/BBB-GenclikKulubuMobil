import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/repositories/place_repository.dart';

/// Program sayfasının üst görselindeki tesis kartının fotoğrafı. Fotoğraf yoksa ya da istek düşerse kart tesis
/// ikonuyla kalır (sayfanın asıl içeriği değil).
class FacilityPhotoViewModel extends LoadableViewModel<String?> {
  FacilityPhotoViewModel(this._repo, this.placeId);

  final PlaceRepository _repo;
  final String placeId;

  String? get url => state.dataOrNull;

  @override
  Object? get memoKey => placeId;

  @override
  Future<ApiResult<String?>> fetch() => _repo.photo(placeId);

  @override
  bool isEmpty(String? data) => data == null;
}
