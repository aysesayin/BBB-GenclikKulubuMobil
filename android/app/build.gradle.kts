import java.util.Base64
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

// Demo (mock veri) sürüm derlemesi mağaza uygulamasıyla karışmasın: ayrı paket adı (`com.bbb.genclikkulubu.demo`), ayrı
// ad, mağaza anahtarıyla imzalanmaz (debug anahtarı). Açık işaret `-Pdemo=true` (CI dev: `flutter build apk --android-project-arg=demo=true`);
// işaret unutulsa da Flutter'ın ilettiği dart-define'larda `BACKEND=mock` / `MOCK=true` varsa demo sayılır.
val dartDefines: List<String> = (project.findProperty("dart-defines") as String?)
    ?.split(",")
    ?.mapNotNull { runCatching { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }.getOrNull() }
    ?: emptyList()
val isDemo = project.findProperty("demo")?.toString() == "true" ||
    dartDefines.any { it == "BACKEND=mock" || it == "MOCK=true" }

// Sürüm APK'sında yerel kütüphaneler (.so: Flutter motoru, uygulama kodu, QR okuyucu) paketin içinde sıkıştırılır:
// APK dosyası yaklaşık %40 küçülür, sistem kurulumda bir kez açar (çalışma hızı değişmez). App Bundle (Play) ve debug
// derlemesi etkilenmez: Play indirmeyi kendisi sıkıştırır ve sıkıştırılmamış .so cihazda ikinci kopya bırakmaz.
val compressNativeLibs = gradle.startParameter.taskNames.any {
    it.contains("assemble", ignoreCase = true) && it.contains("Release", ignoreCase = true)
}

// Flutter'ın ilettiği işlemci mimarileri (`--target-platform`). x86_64 istenmediyse eklentilerin (QR okuyucu) x86_64
// kütüphaneleri de pakete girmez: Flutter motoru olmadan yalnız onlar kalsaydı Play paketi x86_64 cihaza verir, uygulama
// orada açılmazdı.
val targetPlatforms = (project.findProperty("target-platform") as String?)?.split(",") ?: emptyList()
val withoutX64 = targetPlatforms.isNotEmpty() && "android-x64" !in targetPlatforms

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
        applicationId = "com.bbb.genclikkulubu"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26 // health (Health Connect) en az 26 ister
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "app_name", "Gençlik Kulübü")
    }

    // Uygulamanın dilleri (LocaleController.supported): kütüphanelerin (AndroidX, Play Hizmetleri, Firebase) öteki dillerdeki
    // metinleri pakete girmez.
    androidResources {
        localeFilters += listOf("tr", "en", "ar", "de", "ru", "zh")
    }

    packaging {
        jniLibs {
            useLegacyPackaging = compressNativeLibs
            if (withoutX64) excludes += listOf("lib/x86_64/**", "lib/x86/**")
        }
    }

    // APK'ya şifreli bağımlılık listesi eklenmez (yalnız Play Console okur; App Bundle'da kalır).
    dependenciesInfo {
        includeInApk = false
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
            if (isDemo) {
                applicationIdSuffix = ".demo"
                versionNameSuffix = "-demo"
                resValue("string", "app_name", "Gençlik Kulübü DEMO")
            }
            signingConfig = if (isDemo) {
                // Demo paketi mağaza anahtarını hiç kullanmaz: sızsa da mağaza uygulamasının güncellemesi sayılmaz.
                signingConfigs.getByName("debug")
            } else if (hasReleaseKey) {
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

dependencies {
    // BU'AN adım görevi: telefonun adım geçmişi (Recording API; Google hesabı gerekmez, veri telefonda kalır).
    implementation("com.google.android.gms:play-services-fitness:21.2.0")
}
