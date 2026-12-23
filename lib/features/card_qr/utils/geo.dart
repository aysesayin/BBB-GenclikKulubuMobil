import 'package:geolocator/geolocator.dart';

import '../../../data/models/card/digital_card.dart';
import '../../map/location/location_provider.dart';

/// Check-in için konum. İzin istemez, pencere açmaz (servis kapalıysa okumaz); yalnız önceden verilmişse gönderir.
// TODO(varsayım): konum izni A akışındaki izin ekranında alınır; burada sorulmaz, yoksa geo=null gider.
Future<GeoPoint?> currentGeoIfPermitted() async {
  try {
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever || perm == LocationPermission.unableToDetermine) {
      return null;
    }
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: GeolocatorLocationProvider.silentSettings(LocationAccuracy.medium, const Duration(seconds: 4)),
    );
    return GeoPoint(pos.latitude, pos.longitude);
  } on Object {
    return null;
  }
}

/// Konum neden alınamadı: ekran nedene göre söyler ve izin / konum servisi ayarına götürür.
enum GeoIssue {
  /// İzin şimdi reddedildi; "Tekrar dene" yeniden sorar.
  denied,

  /// İzin kalıcı kapalı (iOS'ta ilk retten sonra): yalnız uygulama ayarlarından açılır.
  deniedForever,

  /// Telefonun konum servisi kapalı.
  serviceOff,

  /// Konum süresinde alınamadı (kapalı alan) ya da okunamadı.
  timeout;

  /// Ayarlara gitmek gerekiyor mu (yeniden denemek yetmez).
  bool get needsSettings => this == deniedForever || this == serviceOff;
}

/// [currentGeoRequesting] konumu alamazsa fırlatır.
class GeoUnavailable implements Exception {
  const GeoUnavailable(this.issue);
  final GeoIssue issue;
}

/// Canlı merkeze geliş: konum zorunlu → izin yoksa bir kez sorulur; doğrulukla döner. Alınamazsa [GeoUnavailable].
Future<GeoPoint?> currentGeoRequesting() async {
  LocationPermission perm;
  try {
    if (!await Geolocator.isLocationServiceEnabled()) throw const GeoUnavailable(GeoIssue.serviceOff);
    perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
  } on GeoUnavailable {
    rethrow;
  } on Object {
    throw const GeoUnavailable(GeoIssue.timeout);
  }
  if (perm == LocationPermission.deniedForever) throw const GeoUnavailable(GeoIssue.deniedForever);
  if (perm == LocationPermission.denied || perm == LocationPermission.unableToDetermine) throw const GeoUnavailable(GeoIssue.denied);
  try {
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
    );
    return GeoPoint(pos.latitude, pos.longitude, accuracy: pos.accuracy);
  } on Object {
    throw const GeoUnavailable(GeoIssue.timeout);
  }
}

/// [issue]'ya göre izin (uygulama) ya da konum servisi ayarını açar.
Future<void> openGeoSettings(GeoIssue issue) async {
  try {
    if (issue == GeoIssue.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  } on Object {
    // desteklenmiyor
  }
}

/// Kamera izni reddedildiyse uygulama ayarlarını açar (geolocator yardımcı API'si).
Future<void> openAppSettings() async {
  try {
    await Geolocator.openAppSettings();
  } on Object {
    // desteklenmiyor
  }
}
