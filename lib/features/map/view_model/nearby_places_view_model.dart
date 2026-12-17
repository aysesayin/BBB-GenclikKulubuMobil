import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/places/place.dart';
import '../../../data/repositories/place_repository.dart';
import '../location/location_provider.dart';
import '../utils/pin_clustering.dart';

/// Yakındaki yer + hesaplanmış mesafe.
class NearbyPlace {
  const NearbyPlace(this.place, this.distanceMeters);

  final PlaceSummary place;
  final int distanceMeters;
}

/// "Yakınımdaki yerler" sayfası. Konum izni yoksa / alınamazsa Bursa merkezine göre sıralar
/// (zarif geri dönüş) ve [locationStatus] ile kullanıcıya nedenini söyler. [only] verilirse yalnız ona uyan yerler
/// listelenir (ör. Gençlik Merkezleri listesi: [isYouthCenter]).
class NearbyPlacesViewModel extends LoadableViewModel<List<NearbyPlace>> {
  NearbyPlacesViewModel(
    this._repo,
    this._location, {
    LatLng? knownLocation,
    bool Function(PlaceSummary)? only,
    this.locationWait = defaultLocationWait,
  }) : _known = knownLocation,
       _only = only;

  /// Konum en çok bu kadar beklenir. Daha uzun sürerse (izin penceresi; kapalı alanda GPS 10 sn'ye kadar sürer) liste
  /// önce Bursa merkezine göre çizilir, konum gelince iskeletsiz yeniden sıralanır.
  static const defaultLocationWait = Duration(milliseconds: 1200);

  final Duration locationWait;

  final PlaceRepository _repo;
  final LocationProvider _location;
  final bool Function(PlaceSummary)? _only;
  LatLng? _known;

  /// Gençlik merkezi mi: kategorisi gençlik (`youth` ikonu; canlıda `genclik` kategorisi) ya da adında "gençlik" geçer.
  static bool isYouthCenter(PlaceSummary p) => p.icon == 'youth' || trLower(p.name).contains('gençlik');

  LocationStatus? _status;
  LocationStatus? get locationStatus => _status;

  LatLng _origin = bursaCenter;
  LatLng get origin => _origin;

  bool get usingFallback => _status != null && _status != LocationStatus.ok;

  static const _distance = Distance();

  /// Son gelen yer listesi (geç gelen konuma göre yeniden sıralamak için).
  List<PlaceSummary> _places = const [];

  /// Yeniden açılınca liste son sıralamasıyla hemen çizilir, konum ve liste arkada tazelenir.
  @override
  Object? get memoKey => _only == null ? 'all' : 'youth';

  @override
  Future<ApiResult<List<NearbyPlace>>> fetch() async {
    // Liste konumu beklemez: ikisi aynı anda istenir (canlı uç konuma göre süzmez; sıralama cihazda).
    final from = _known ?? _origin;
    final places = _repo.nearby(lat: from.latitude, lng: from.longitude);
    final known = _known;
    if (known != null) {
      _status = LocationStatus.ok;
      _origin = known;
    } else {
      final locating = _location.current();
      // `then` ile türü boş olabilir yapılır: `onTimeout: () => null` aksi hâlde çalışma anında tür hatası verirdi.
      final r = await locating.then<LocationResult?>((r) => r).timeout(locationWait, onTimeout: () => null);
      if (r != null) {
        _use(r);
      } else {
        unawaited(locating.then(_lateFix));
      }
    }
    final result = await places;
    if (result case Success(:final data)) _places = data;
    return result.map(_sorted);
  }

  void _use(LocationResult r) {
    _status = r.isOk ? LocationStatus.ok : r.status;
    _origin = r.position ?? bursaCenter;
    if (r.isOk) _known = r.position;
  }

  /// Geç gelen konum: çizili liste ona göre yeniden sıralanır; liste henüz gelmediyse gelince bu konumla sıralanır.
  void _lateFix(LocationResult r) {
    if (isDisposed) return;
    _use(r);
    if (state case ViewSuccess(:final fromCache) when _places.isNotEmpty) {
      state = ViewSuccess(_sorted(_places), fromCache: fromCache);
    } else {
      notify();
    }
  }

  List<NearbyPlace> _sorted(List<PlaceSummary> places) => places
      .where(_only ?? (_) => true)
      .map((p) => NearbyPlace(p, _distance.as(LengthUnit.Meter, _origin, LatLng(p.lat, p.lng)).round()))
      .toList()
    ..sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));

  @override
  bool isEmpty(List<NearbyPlace> data) => data.isEmpty;

  Future<bool> openLocationSettings() => _location.openSettings();
}
