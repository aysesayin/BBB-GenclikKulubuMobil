import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum LocationStatus { ok, denied, deniedForever, serviceDisabled, error }

class LocationResult {
  const LocationResult(this.status, [this.position]);

  final LocationStatus status;
  final LatLng? position;

  bool get isOk => status == LocationStatus.ok && position != null;
}

/// Cihaz konumu soyutlaması (ViewModel testlerinde taklit edilir).
abstract interface class LocationProvider {
  /// İzin ister ve anlık konumu döner. İzin yok / servis kapalı → hata durumu (asla fırlatmaz).
  Future<LocationResult> current();

  /// Uygulama ayarlarını açar (kalıcı ret sonrası).
  Future<bool> openSettings();
}

class GeolocatorLocationProvider implements LocationProvider {
  const GeolocatorLocationProvider();

  @override
  Future<LocationResult> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return const LocationResult(LocationStatus.serviceDisabled);
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return const LocationResult(LocationStatus.denied);
      if (permission == LocationPermission.deniedForever) return const LocationResult(LocationStatus.deniedForever);
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 10)),
      );
      _remember(pos.latitude, pos.longitude);
      return LocationResult(LocationStatus.ok, LatLng(pos.latitude, pos.longitude));
    } on Object {
      final last = await _lastKnown();
      return last == null ? const LocationResult(LocationStatus.error) : LocationResult(LocationStatus.ok, last);
    }
  }

  Future<LatLng?> _lastKnown() async {
    try {
      final p = await Geolocator.getLastKnownPosition();
      return p == null ? null : LatLng(p.latitude, p.longitude);
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> openSettings() => Geolocator.openAppSettings();

  /// Son bulunan konum ve zamanı: harita ya da "Konumu aç" konumu bulunca Keşfet yenilemesi beklemeden kullanır.
  static (DateTime, double, double)? _recent;
  static const recentTtl = Duration(minutes: 5);

  /// Son bilinen konum yoksa anlık konum için en çok bu kadar beklenir (Keşfet akışı konumu 2 sn bekler).
  static const quickFixLimit = Duration(milliseconds: 1800);

  static void _remember(double lat, double lng) => _recent = (DateTime.now(), lat, lng);

  /// İzin önceden verilmişse cihaz konumu; izin istemez (Keşfet'teki "Yakınındaki Yerler", fırsat mesafeleri).
  /// Sıra: son [recentTtl] içinde bulunan konum → son bilinen konum → düşük doğrulukla anlık konum (en çok
  /// [quickFixLimit]). Son bilinen konum Android'de çoğu zaman boştur, web'de hiç yoktur; yalnız ona bakmak konumu
  /// açık kişiyi "konumun kapalı" gösteriyordu. İzin yok, servis kapalı ya da konum alınamadı → null.
  static Future<(double, double)?> grantedLastKnown() async {
    if (_recent case (final at, final lat, final lng) when DateTime.now().difference(at) < recentTtl) return (lat, lng);
    try {
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) return null;
      Position? p;
      try {
        p = await Geolocator.getLastKnownPosition();
      } on Object {
        p = null; // web: desteklenmez
      }
      p ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: quickFixLimit),
      );
      _remember(p.latitude, p.longitude);
      return (p.latitude, p.longitude);
    } on Object {
      return null;
    }
  }
}
