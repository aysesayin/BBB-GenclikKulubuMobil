import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/di/locator.dart';

/// A8 kart destesindeki izinler (üstten alta sıra tasarımdaki gibi).
enum OnbPermission { location, notifications, motion }

/// OS izin istemlerinin soyutlaması (ViewModel testlerinde taklit edilir).
abstract interface class PermissionGateway {
  Future<bool> request(OnbPermission permission);
}

class DevicePermissionGateway implements PermissionGateway {
  const DevicePermissionGateway({Future<bool> Function()? notifications}) : _notifications = notifications;

  /// Bildirim izni; verilmezse push servisi ([PushService.requestPermission]).
  final Future<bool> Function()? _notifications;

  @override
  Future<bool> request(OnbPermission permission) async {
    try {
      return switch (permission) {
        OnbPermission.location => await _location(),
        // Push kurulu değilse (mock / Firebase ayarı yok) kart yalnız tanıtımdır: tercih "verdi" kabul edilir.
        OnbPermission.notifications => await _notificationPermission(),
        // TODO(varsayım): permission_handler kurulu değil; Android ACTIVITY_RECOGNITION / iOS Motion
        // izni Adım At (pedometer) ilk açıldığında OS tarafından istenir. Tercih "verdi" kabul edilir.
        OnbPermission.motion => true,
      };
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> _notificationPermission() async {
    if (_notifications case final ask?) return ask();
    final push = pushService();
    return push.available ? push.requestPermission() : true;
  }

  Future<bool> _location() async {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    return p == LocationPermission.whileInUse || p == LocationPermission.always;
  }
}
