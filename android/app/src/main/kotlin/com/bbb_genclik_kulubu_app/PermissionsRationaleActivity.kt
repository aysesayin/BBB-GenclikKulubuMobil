package com.bbb_genclik_kulubu_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout

/**
 * Health Connect izin ekranındaki "gizlilik politikası" bağlantısı: sitedeki güncel politikayı gösterir (Play Console'da
 * yazan adresin aynısı). Flutter açılmaz; dışarıdan gelen isteğin verisi okunmaz, hep aynı adres açılır. Sayfanın metni
 * sunucudan hazır gelir, JavaScript kapalıdır. Politikadaki bağlantılar tarayıcıda açılır.
 */
class PermissionsRationaleActivity : Activity() {
    private var web: WebView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val view = WebView(this)
        web = view
        view.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val url = request.url
                if (url.scheme == "https" && url.host == POLICY.host && url.path == POLICY.path) return false
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, url))
                } catch (_: ActivityNotFoundException) {
                    // Bağlantıyı açacak uygulama yok: sayfada kalınır.
                }
                return true
            }
        }
        val root = FrameLayout(this)
        root.addView(view)
        // Android 15+: içerik durum ve gezinme çubuklarının altına çizilir, sayfa arada kalsın.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            root.setOnApplyWindowInsetsListener { v, insets ->
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                v.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                WindowInsets.CONSUMED
            }
        }
        setContentView(root)
        // Açık temada çubuk simgeleri koyu: beyaz zeminde görünsün.
        val night = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && !night) {
            val light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            window.insetsController?.setSystemBarsAppearance(light, light)
        }
        view.loadUrl(POLICY.toString())
    }

    override fun onDestroy() {
        web?.destroy()
        web = null
        super.onDestroy()
    }

    private companion object {
        val POLICY: Uri = Uri.parse("https://bbbgenclikkulubu.com/yasal/gizlilik-politikasi")
    }
}
