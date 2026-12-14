import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kart bilgisi girilen ekranın görüntüsü alınmasın: Android `FLAG_SECURE` (ekran görüntüsü, kayıt ve son uygulamalar
/// önizlemesi siyah; MainActivity), iOS'ta görüntü engellenemediği için uygulama arka plana geçerken ve ekran
/// kaydedilirken içerik örtülür (AppDelegate). Kanal yoksa (web, test) sessizce atlanır.
abstract final class SecureScreen {
  /// Yerel taraftaki ad ile aynı olmalı (MainActivity.kt, AppDelegate.swift).
  static const channel = MethodChannel('genclik/secure_screen');

  static Future<void> set({required bool on}) => _invoke('set', on);

  /// iOS: ekran kaydedilir / paylaşılırken örtünün ortasında yazan açıklama (uygulamanın dilinde). Örtü dokunuşları
  /// geçirir; kişi neden boş ekran gördüğünü ve geri dönebileceğini bilsin. Android'de görüntü zaten siyahtır.
  static Future<void> describe(String text) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    await _invoke('reason', text);
  }

  static Future<void> _invoke(String method, Object arguments) async {
    if (kIsWeb) return;
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Kanalı olmayan ortam (test, masaüstü).
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint('[secure-screen] $e');
    }
  }
}
