import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Sürüm imzası: android/key.properties (git dışı; şablon android/key.properties.example).
// Dosya yoksa sürüm derlemesi debug anahtarıyla imzalanır — yalnız iç test; Play Store kabul etmez.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasReleaseKey = keystoreProperties.getProperty("storeFile")?.isNotBlank() == true

// App Link / Universal Link alanı (OIDC ve ödeme dönüşü). Uygulamadaki LIVE_SITE ile aynı olmalı.
// Öncelik: APP_LINK_HOST ortam değişkeni → -PappLinkHost → test alanı.
val appLinkHost: String = System.getenv("APP_LINK_HOST")
    ?: (project.findProperty("appLinkHost") as String?)
    ?: "genclik.bursa.bel.tr"

android {
    namespace = "com.bbb_genclik_kulubu_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.bbb_genclik_kulubu_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26 // health (Health Connect) en az 26 ister
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "app_name", "Gençlik Kulübü")
        manifestPlaceholders["appLinkHost"] = appLinkHost
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        // Debug derlemesi mağazadaki uygulamayla çakışmasın: ayrı paket adı + ayrı isim, yan yana kurulur.
        debug {
            applicationIdSuffix = ".dev"
            resValue("string", "app_name", "Gençlik Kulübü DEV")
        }
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                // ASCII: Windows konsolu Türkçe karakterleri bozuyor.
                logger.warn("UYARI: android/key.properties yok - surum derlemesi debug anahtariyla imzalaniyor (magazaya yuklenemez).")
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
