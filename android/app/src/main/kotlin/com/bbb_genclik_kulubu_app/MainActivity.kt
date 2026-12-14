package com.bbb_genclik_kulubu_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    // Push kanalları (kullanıcı Ayarlar'dan kategori bazında kapatabilir). Kimlikler backend'in gönderdiği
    // `android.notification.channel_id` ile aynı; kanalı olmayan bildirim manifestteki varsayılana ("duyuru") düşer.
    // Var olan kanalı yeniden oluşturmak yalnız ad / açıklamayı günceller, kullanıcının ayarına dokunmaz.
    private fun createNotificationChannels() {
        val manager = getSystemService(NotificationManager::class.java) ?: return
        fun channel(id: String, name: Int, desc: Int, importance: Int) =
            NotificationChannel(id, getString(name), importance).apply { description = getString(desc) }
        manager.createNotificationChannels(
            listOf(
                channel("islem", R.string.channel_islem_name, R.string.channel_islem_desc, NotificationManager.IMPORTANCE_HIGH),
                channel("hatirlatma", R.string.channel_hatirlatma_name, R.string.channel_hatirlatma_desc, NotificationManager.IMPORTANCE_DEFAULT),
                channel("buan", R.string.channel_buan_name, R.string.channel_buan_desc, NotificationManager.IMPORTANCE_DEFAULT),
                channel("duyuru", R.string.channel_duyuru_name, R.string.channel_duyuru_desc, NotificationManager.IMPORTANCE_DEFAULT),
            ),
        )
    }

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
