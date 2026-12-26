package com.bbb_genclik_kulubu_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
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

    // Etkinlik dışa açık (başlatıcı): başka bir uygulamanın intent'indeki "route" extra'sı açılışı (splash) atlatıp iç
    // ekranı açmasın. "/" → Dart tarafı Routes.splash ile başlar. Bildirim hedefi buradan değil, firebase_messaging'den gelir.
    override fun getInitialRoute(): String = "/"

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
        // BU'AN adım görevi: telefonun adım geçmişi (Recording API).
        StepHistory.register(this, flutterEngine.dartExecutor.binaryMessenger)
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
        // Uygulama ikonu (Dart: AppIconPlatform.channel).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AppIcons.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "current" -> result.success(AppIcons.current(this))
                "set" -> {
                    val code = call.arguments as? String
                    if (code == null || code !in AppIcons.aliases) {
                        result.error("bilinmeyen-ikon", "Uygulama ikonu tanınmıyor: $code", null)
                    } else {
                        pendingIcon = code.takeIf { it != AppIcons.current(this) }
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Uygulamadan çıkınca uygulanacak ikon (null: değişiklik yok). */
    private var pendingIcon: String? = null

    // Görünen etkinliğin takma adını kapatmak Android'de etkinliği kapatır; ikon bu yüzden uygulama arka plandayken
    // değiştirilir. Dönüşte uygulama baştan açılır.
    override fun onStop() {
        super.onStop()
        if (isChangingConfigurations) return
        pendingIcon?.let { AppIcons.apply(this, it) }
        pendingIcon = null
    }
}

/**
 * Ana ekran simgesi: manifestteki AppIcon* takma adlarından açık olanınki. Kodlar paneldeki seçimle aynı
 * (`VARSAYILAN|KIS|MILLI|DINI|KUTLAMA`).
 */
private object AppIcons {
    const val CHANNEL = "genclik/app_icon"
    private const val DEFAULT = "VARSAYILAN"

    val aliases = mapOf(
        DEFAULT to "AppIconDefault",
        "KIS" to "AppIconKis",
        "MILLI" to "AppIconMilli",
        "DINI" to "AppIconDini",
        "KUTLAMA" to "AppIconKutlama",
    )

    private fun component(context: Context, alias: String): ComponentName {
        // Takma ad adları manifestte göreli (namespace'e göre); applicationId'den (".dev" eki) farklı olabilir.
        val namespace = MainActivity::class.java.name.substringBeforeLast('.')
        return ComponentName(context.packageName, "$namespace.$alias")
    }

    private fun isEnabled(context: Context, code: String): Boolean =
        when (context.packageManager.getComponentEnabledSetting(component(context, aliases.getValue(code)))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> code == DEFAULT // manifestte yalnız varsayılan açık
            else -> false
        }

    fun current(context: Context): String = aliases.keys.firstOrNull { it != DEFAULT && isEnabled(context, it) } ?: DEFAULT

    /** Önce yeni takma ad açılır, sonra ötekiler kapanır: arada simgesiz kalınmaz. Durumu zaten doğru olana dokunmaz. */
    fun apply(context: Context, code: String) {
        val pm = context.packageManager
        fun set(other: String, on: Boolean) {
            if (isEnabled(context, other) == on) return
            // Manifestteki hâline dönüşte DEFAULT yazılır: varsayılana dönünce iz kalmaz.
            val manifestOn = other == DEFAULT
            val state = when {
                on == manifestOn -> PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
                on -> PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                else -> PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
            pm.setComponentEnabledSetting(component(context, aliases.getValue(other)), state, PackageManager.DONT_KILL_APP)
        }
        set(code, true)
        aliases.keys.filter { it != code }.forEach { set(it, false) }
    }
}
