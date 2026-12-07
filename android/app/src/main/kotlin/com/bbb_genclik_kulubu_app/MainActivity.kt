package com.bbb_genclik_kulubu_app

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Kod / QR gösterilirken ekran uykuya geçmesin (Dart: KeepAwake.channel). Bayrak yalnız bu pencere için geçerli;
        // ekrandan çıkınca Dart tarafı kapatır.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "genclik/keep_awake").setMethodCallHandler { call, result ->
            if (call.method != "set") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (call.arguments == true) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
            result.success(null)
        }
        // Kart bilgisi girilirken (ödeme ve 3D Secure ekranı) ekran görüntüsü, kayıt ve son uygulamalar önizlemesi
        // engellenir (Dart: SecureScreen.channel). Ekrandan çıkınca Dart tarafı kapatır.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "genclik/secure_screen").setMethodCallHandler { call, result ->
            if (call.method != "set") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (call.arguments == true) {
                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            result.success(null)
        }
    }
}
