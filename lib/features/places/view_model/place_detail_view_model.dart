import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/places/place.dart';
import '../../../data/repositories/place_repository.dart';
import '../utils/directions.dart';

/// G4 · Yer / tesis detayı (gençlik merkezi, spor tesisi, tiyatro…).
class PlaceDetailViewModel extends LoadableViewModel<PlaceDetail> {
  PlaceDetailViewModel(this._repo, this.placeId);

  final PlaceRepository _repo;
  final String placeId;

  int _galleryIndex = 0;
  int get galleryIndex => _galleryIndex;

  bool? _favorite;
  bool _favoriteBusy = false;

  /// Canlıda `favorilerim` / `favori` uçlarıyla eşitlenir (mock: yalnız istemcide).
  bool get favorite => _favorite ?? state.dataOrNull?.favorite ?? false;

  int get galleryCount {
    final n = state.dataOrNull?.gallery.length ?? 0;
    return n == 0 ? 1 : n;
  }

  /// Yol tarifi adresi (konum yoksa null → buton pasif).
  Uri? get directions {
    final d = state.dataOrNull;
    return d == null ? null : directionsUri(d.lat, d.lng);
  }

  @override
  Object? get memoKey => placeId;

  @override
  Future<ApiResult<PlaceDetail>> fetch() => _repo.detail(placeId);

  void setGalleryIndex(int i) {
    final clamped = i.clamp(0, galleryCount - 1);
    if (clamped == _galleryIndex) return;
    _galleryIndex = clamped;
    notify();
  }

  /// İyimser çevirir; sunucu reddederse eski duruma döner ve hatayı verir (null = başarılı / meşgul).
  Future<AppException?> toggleFavorite() async {
    if (_favoriteBusy) return null;
    _favoriteBusy = true;
    final before = favorite;
    _favorite = !before;
    notify();
    final r = await _repo.toggleFavorite(placeId, current: before);
    _favoriteBusy = false;
    if (isDisposed) return null;
    switch (r) {
      case Success(:final data):
        _favorite = data;
        notify();
        return null;
      case Failure(:final error):
        _favorite = before;
        notify();
        return error;
    }
  }
}
