import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kart bilgisi girilen ekranın görüntüsü alınmasın: Android `FLAG_SECURE` (ekran görüntüsü, kayıt ve son uygulamalar
/// önizlemesi siyah; MainActivity), iOS'ta görüntü engellenemediği için uygulama arka plana geçerken ve ekran
/// kaydedilirken içerik örtülür (AppDelegate). Kanal yoksa (web, test) sessizce atlanır.
abstract final class SecureScreen {
  /// Yerel taraftaki ad ile aynı olmalı (MainActivity.kt, AppDelegate.swift).
  static const channel = MethodChannel('genclik/secure_screen');

  static Future<void> set({required bool on}) async {
    if (kIsWeb) return;
    try {
      await channel.invokeMethod<void>('set', on);
    } on MissingPluginException {
      // Kanalı olmayan ortam (test, masaüstü).
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint('[secure-screen] $e');
    }
  }
}
