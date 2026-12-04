import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'brightness_boost.dart';

/// Kod/QR gösterilirken ekranı "uyanık" tutar: parlaklık %100 ([BrightnessBoost]) + uyku kilidi (ekran kendiliğinden
/// kararıp kilitlenmez). Kilit uygulamanın kendi kanalıyla ([channel]) kurulur: Android `FLAG_KEEP_SCREEN_ON`
/// (MainActivity), iOS `isIdleTimerDisabled` (AppDelegate). `wakelock_plus` bu Dart SDK'sıyla `package_info_plus`
/// 10 ile çakıştığı için kullanılmadı. Kanal yoksa (web, test) kilit sessizce atlanır.
class KeepAwake {
  KeepAwake({BrightnessBoost? boost}) : _boost = boost ?? BrightnessBoost();

  /// Yerel taraftaki ad ile aynı olmalı (MainActivity.kt, AppDelegate.swift).
  static const channel = MethodChannel('genclik/keep_awake');

  final BrightnessBoost _boost;
  bool _active = false;
  bool get active => _active;

  /// Parlaklık artırıldıysa true (UI "Parlaklık %100" çipi).
  Future<bool> enable() async {
    _active = true;
    final bright = await _boost.enable();
    await _setWakeLock(true);
    return bright;
  }

  Future<void> disable() async {
    if (!_active) return;
    _active = false;
    await _setWakeLock(false);
    await _boost.restore();
  }

  Future<void> _setWakeLock(bool on) async {
    if (kIsWeb) return;
    try {
      await channel.invokeMethod<void>('set', on);
    } on MissingPluginException {
      // Kanalı olmayan ortam (test, masaüstü): ekran işletim sisteminin süresiyle kararır.
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint('[keep-awake] $e');
    }
  }
}
