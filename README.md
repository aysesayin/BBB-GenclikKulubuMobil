# Bursa Büyükşehir Gençlik Kulübü — Mobil Uygulama

Flutter (MVVM + Repository) ile yeniden tasarlanan Gençlik Kulübü uygulaması. Tasarım kaynağı:
Claude Design canvas'ı (B · Keşfet, C · Fırsatlar, D · Kartım, E · BUAN, F · Oyunlar, G · Etkinlik, H · Hizmetler, I · Profil, S · Durumlar, A · Giriş akışı).

- Android paket adı: `com.bbb.genclikkulubu` (debug `….dev`, demo/mock sürüm `….demo`; minSdk 26, Health Connect için) · iOS 15+ (yalnız iPhone)
- Arayüz Türkçe; İngilizce, Arapça (sağdan sola), Almanca, Rusça ve Çince Ayarlar'dan seçilir (sunucuda etkin diller, `LocaleController`; `lib/l10n`)
- Açık / koyu tema (P1 · Bursa Klasik token'ları), dinamik yazı boyutu, "hareketi azalt" desteği
- Varsayılan veri kaynağı **canlı sistem** (genclik.bursa.bel.tr); mock (`assets/mock/*.json`) yalnız açıkça istenirse

## Çalıştırma

Flutter 3.38 (Dart 3.10). Bu makinede SDK `C:\flutter` altında; PATH'e ekleyin ya da tam yol kullanın.

```bash
flutter pub get
```

```bash
dart run tool/codegen.dart --build
```

`lib/l10n/generated` yalnız bu betikle üretilir (`l10n.yaml` bilerek yok; ayarlar `tool/codegen.dart` içinde).
`.arb` parçalarını değiştirdikten sonra betiği yeniden çalıştırın. "Type 'AppLocalizations' not found" hatası görürseniz
aynı komut çözer.

```bash
flutter run --dart-define=ENV=dev
```

Flavor'lar: `ENV=dev|staging|prod`, `BACKEND=live|mock` (varsayılan `live`; eski kısayol `MOCK=true` = mock).
Mock yalnız geliştirme/demo içindir: `--dart-define=BACKEND=mock`. Tüm adresler yalnız `lib/core/network/api_endpoints.dart` içinde.

Demo (mock) girişi: T.C. Kimlik No `10000000146` + herhangi bir şifre (`yanlis123` hatalı şifre durumunu gösterir).
Kayıt akışında SMS kodu `481926`.

## Web test sürümü

- Herkese açık adres: https://aysesayin.github.io/BBB-GenclikKulubuMobil/ (`gh-pages` dalı, demo veri; son yayın
  20 Eki 2026, güncel uygulamayı yansıtmaz).
- Yeniden yayınlamak için:

```bash
flutter build web --release --dart-define=BACKEND=mock --no-web-resources-cdn --pwa-strategy=none --base-href /BBB-GenclikKulubuMobil/ -o build/web_pages
```

  Sonra `build/web_pages` içeriğini (`.nojekyll` dahil, `canvaskit/skwasm*` hariç) `gh-pages` dalına gönderin.

## Kalite

```bash
flutter analyze
```

```bash
flutter test
```

- `flutter analyze` 0 sorun vermeli. `flutter test`: her ViewModel için unit test; kayıt, fırsat yakala, ödül takası
  ve sepet akışları için widget testleri; ekran duman testleri 393 / 360 px, açık / koyu.
- CI: `.github/workflows/ci.yml` (analyze + test + dev/staging/prod APK + imzasız iOS)

## Klasörler

```
lib/
  core/       ağ (Dio, interceptor'lar, mock), DI (get_it), router (go_router), tema, ortak bileşenler, yardımcılar
  data/       freezed modeller, servisler (uzak veri), repository'ler (soyut + uygulama)
  features/   splash · onboarding · auth · home · search · notifications · stories · opportunities · card_qr
              buan (cüzdan, pazar, lig, rozet, geçmiş) · buan/tasks (şans, izle, adım, quiz, davet, çek) · games
              events · map · places · services (havuz, spor okulu, tenis, sepet, ödeme, başvurular) · profile
              catalog (takvim) · content (haber, sayfa) · faq · firm (firma paneli) · ratings
  l10n/       parts/*.arb (özellik başına) → arb/ (birleşik) → generated/
assets/mock/  API sözleşme örnekleri (düz dosya adları, bkz. docs/ARCHITECTURE.md)
tool/         codegen.dart (l10n + build_runner), live_proxy.dart (web'de canlı), branding/ (simge ve mağaza
              görselleri)
docs/         ARCHITECTURE.md (kurallar), CANLI_API_ESLEME.md (canlı API), WEB_MOBIL_API_ESLEME.md (site ↔ mobil),
              MOBIL_EKSIKLER.md (açık işler), BACKEND_EKIBI_TALEPLER.md, canliya-gecis/ (yayın listesi)
```

## Canlı API (genclik.bursa.bel.tr) — `BACKEND=live`

Canlı mod (varsayılan), belediyenin gerçek sistemine (`https://genclik.bursa.bel.tr/api/v1`, zarfsız Türkçe uçlar, RFC 9457
hatalar) `lib/data/services/live/*` uyarlayıcılarıyla bağlanır; ekranlar ve modeller değişmez. Giriş yalnız
**Bursa Hesabı** (hesap.bursa.bel.tr, OIDC) ile yapılır; dönüş adresi mobil kanalda
`https://genclik.bursa.bel.tr/uygulama/giris-donus`, mobil kanal kapalıysa `…/giris/donus`. Giriş sayfası uygulama
içi pencerede (WebView) açılır; pencere dönüş adresine gidişi sayfa yüklenmeden yakalar (App Link / Universal Link
yok). Kişi pencereyi kapatırsa giriş iptal olur; çıkışta pencere çerezleri silinir. Canlı modda **mock veri hiç gösterilmez**: karşılığı olmayan ya da okunamayan bölümler
çizilmez, yolları Keşfet'e döner; uygulamada "Yakında" yazmaz. Veri gelmeyen listeler boş durum tasarımını gösterir. Ayrıntı ve eşleme tablosu: `docs/CANLI_API_ESLEME.md`.

```bash
flutter run -d <android-cihaz> --dart-define=BACKEND=live
```

**Web'de canlı mod:** canlı sunucu CORS'a izin vermediğinden tarayıcı doğrudan bağlanamaz. Yerel proxy
(`tool/live_proxy.dart`) yalnız `localhost`'ta dinler, `/api/v1/**` isteklerini canlı sunucuya iletir ve CORS
başlıklarını ekler:

```bash
dart run tool/live_proxy.dart
```

```bash
flutter run -d web-server --web-port 8691 --dart-define=BACKEND=live --dart-define=LIVE_API_BASE=http://localhost:8091/api/v1
```

Web'de yalnız herkese açık uçlar (Keşfet, etkinlikler, havuz/spor okulu listeleri, arama) denenebilir; Bursa Hesabı
girişi uygulama içi pencerede (WebView) açıldığından web'de tamamlanamaz.

## Mağaza (sürüm) derlemesi

Sürüm derlemesi **canlı** sisteme bağlanır (varsayılan `BACKEND=live`).

**Google Play paketi tek komutla** hazırlanır; sürümü kendisi artırır, yayın tarihini derleme günü yapar:

```bash
dart run tool/play_paket.dart            # 1.1.0+7 → 1.1.1+8 (son hane ve sürüm kodu bir artar)
dart run tool/play_paket.dart --kucuk    # 1.1.3+8 → 1.2.0+9
dart run tool/play_paket.dart --buyuk    # 1.2.0+9 → 2.0.0+10
dart run tool/play_paket.dart --ayni     # sürüm adı kalır, yalnız sürüm kodu artar
dart run tool/play_paket.dart --surum=1.5.0
dart run tool/play_paket.dart --dene     # hiçbir şeyi değiştirmeden ne yapacağını yazar
```

Paket `build/play/<sürüm>+<kod>/` altına konur (`app-release.aab` + `symbols`), `pubspec.yaml`'daki `version` yeni değere
yazılır (commit edin). Derleme düşerse pubspec değişmez. Betiğin çalıştırdığı komut:

```bash
flutter build appbundle --release --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/symbols/<sürüm> --dart-define=ENV=prod --dart-define-from-file=push.prod.json
```

APK (mağaza dışı dağıtım, test cihazı) mimari başına ayrı derlenir; tek APK üç mimarinin kodunu birden taşırdı:

```bash
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/symbols/<sürüm> --dart-define=ENV=prod --dart-define-from-file=push.prod.json
```

- **Paket boyutu (Aralık 2026):** tek APK 87 MB → mimari başına 31,5 MB → bugün arm64 18,0 MB, armeabi-v7a 17,5 MB
  (altı dil ve etkinlik fotoğraflarıyla, `apk_sikistir` sonrası); Play paketi (AAB) 46,4 MB; bunun 15 MB'ı çökme çözme
  verisidir, telefona inmez. x86_64 yalnız öykünücü içindir, pakete girmez;
  Android görselleri kayıpsız WebP'dir (`tool/branding/android_webp.py`).
  APK derlemesinde yerel kütüphaneler sıkıştırılır (`useLegacyPackaging`, yalnız `assemble…Release`; App Bundle'a
  dokunmaz, Play kendi böler), yalnız uygulamanın dillerindeki kaynaklar pakete girer (`localeFilters`). QR okuyucunun ML Kit
  modeli bilerek pakette (Play Hizmetleri olmayan telefonda da çevrimdışı çalışır).
- **APK'yı küçültmek (isteğe bağlı, kayıpsız ~%3,5):** `dart run tool/apk_sikistir.dart` derlenen sürüm APK'larını daha
  sıkı sıkıştırıp `android/key.properties` anahtarıyla yeniden imzalar. Play paketine gerekmez.
- **Fontlar alt kümelenmiş:** `assets/fonts/*.ttf` yalnız Latin + Türkçe harfler, noktalama, para / ok / şekil
  sembollerini taşır (2,8 MB → 0,9 MB). Yeni font ya da ağırlık eklenince aynısı yapılmalı (fonttools):

  ```bash
  pyftsubset Font.ttf --output-file=Font.ttf --layout-features='*' --unicodes="U+0000-017F,U+0186-0192,U+0218-021B,U+0237,U+0259,U+02B0-02FF,U+0300-036F,U+0394,U+03A9,U+03BC,U+03C0,U+1E9E,U+2000-209F,U+20A0-20CF,U+2100-21FF,U+2200-23FF,U+2500-25FF,U+2600-27BF,U+2B00-2BFF,U+FB00-FB06,U+FEFF,U+FFFC-FFFD"
  ```

  Yalnız sabit metinlerde kullanılan iki font daha dardır: Caveat (`brandCity` harfleri), Anton (giriş akışı başlıkları;
  ASCII + Türkçe / Almanca harfler). Metinleri değişince `test/core/font_coverage_test.dart` eksik harfi söyler; özgün
  fonttan `--text="…"` ile yeniden kırpılır.

- **Push (FCM):** ayarlar git dışındaki `push.<ortam>.json`'dan gelir (`--dart-define-from-file`); verilmezse push
  kapalıdır, uygulama yine çalışır. CI bu dosyayı vermediği için CI paketlerinde push kapalı. Ayrıntı:
  `docs/PUSH_BILDIRIM.md` (yalnız yerelde).
- **Karartma (obfuscate):** Dart sınıf ve işlev adları pakette okunmaz; tersine mühendislik zorlaşır, paket küçülür.
  `build/symbols/<sürüm>` klasörü git dışıdır ama **silinmemeli**: o sürümün çökme yığınları yalnız onunla çözülür
  (`flutter symbolize -i yigin.txt -d build/symbols/<sürüm>/app.android-arm64.symbols`). CI sembolleri paketle
  birlikte `symbols-*` olarak saklar.
- **Android imzası:** `android/key.properties.example` → `android/key.properties` (git dışı) + yükleme anahtarı
  `android/app/upload-keystore.jks`. Dosya yoksa derleme uyarı verip debug anahtarıyla imzalar (mağazaya yüklenemez).
  CI'da `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` sırları.
- **Sürüm kodu:** Play ve TestFlight her yüklemede daha büyük bir derleme numarası ister. CI bunu çalıştırma
  numarasından verir (`--build-number=${{ github.run_number }}`). `tool/play_paket.dart` kodu kendisi bulur: pubspec'teki
  `+n` ile `build/play/` altındaki en büyük numaranın bir fazlası. Komutu elle yazarsanız `--build-number=<n>` ile son
  yüklenenden büyük bir numara verin; verilmezse pubspec'teki `+n` kullanılır.
- **Alan adı:** `bbbgenclikkulubu.com` (1 Oca 2027; test dönemi `genclik.bursa.bel.tr` kapandı). Alan değişirse uygulama
  `--dart-define=LIVE_SITE=https://…` ile derlenir.
- **Bursa Hesabı dönüşü:** App Link / Universal Link yok; sunucuda `assetlinks.json` / `apple-app-site-association`
  gerekmez. Dönüş uygulama içi pencerede yakalanır. Sanal POS dönüşü (`/odeme/donus`) de uygulama içi web görünümünde
  biter, banka sonucu sitenin dönüş rotasından API'ye gider.
- **İzinler:** sürüm derlemesinde `pedometer`'ın `ACTIVITY_RECOGNITION` izni ve `local_auth`'un biyometrik izinleri
  kaldırılır (`android/app/src/release/AndroidManifest.xml`). Canlı adım görevi Health Connect / HealthKit
  (`READ_STEPS`) ile çalışır; pedometer ve biyometrik giriş yalnız demo (mock) modunda.
- CI: `dev` = demo (mock) APK, `staging` / `prod` = canlı. Demo sürüm derlemesi (`--android-project-arg=demo=true` ya da
  `--dart-define=BACKEND=mock`) ayrı paket adı `com.bbb.genclikkulubu.demo` ve "Gençlik Kulübü DEMO" adıyla, debug
  anahtarıyla imzalanır: mağaza uygulamasıyla yan yana kurulur, mağaza anahtarını kullanmaz.
- **Zorunlu güncelleme / bakım:** canlıda açılışta `{LIVE_SITE}/mobil/surum.json` okunur (sözleşme:
  `docs/canliya-gecis/mobil/surum.json`). En düşük sürümün altındaki kurulumlar güncelleme ekranında kalır; dosya
  yoksa ya da okunamazsa uygulama normal açılır.
- **Marka görselleri:** uygulama simgesi (Android, iOS, web), dönem ikonları, push durum çubuğu simgesi, açılış ekranı
  ve Play mağaza görselleri (512 simge, 1024×500 öne çıkan görsel) kurum logosundan üretilir
  (`assets/branding/kaynak/logo_isaret_1024.jpg`; Play'deki 512 simge yazılı logodur: `logo_yazili_1024.jpg`). Zemin
  gradyan değil, düz nane rengidir (`tool/branding/brand_sources.dart` › `brandBackground`). Logo değişince önce
  `python -I tool/branding/logo_ayikla.py assets/branding/kaynak/logo_isaret_1024.jpg assets/branding/kaynak` (işaret)
  ve `python -I tool/branding/yazili_ayikla.py assets/branding/kaynak/logo_yazili_1024.jpg assets/branding/kaynak`
  (yazılı logo), sonra sırayla `flutter test tool/branding/render_branding_test.dart`,
  `flutter test tool/branding/render_app_icons_test.dart`, `dart run flutter_launcher_icons` ve
  `dart run flutter_native_splash:create` (ayarlar `flutter_launcher_icons.yaml`, `flutter_native_splash.yaml`).
  `flutter_launcher_icons` `AndroidManifest.xml`'deki dönem ikonlarını ve `project.pbxproj`'daki
  `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`'i bozar: bu iki dosyadaki değişikliği geri alın. Dönem ikonlarının
  küçük görselleri (`assets/images/app_icons/`) GK panelinde de var
  (`panel/super-admin/src/bolumler/icerik/tema/uygulama-ikonlari/`).

## Backend ekibi için

Sunucu ayrı depoda (bbbgenclikkulubu-web); bu depoda backend kodu yok.

- İstenenler: `docs/BACKEND_EKIBI_TALEPLER.md`; uç eşlemesi: `docs/CANLI_API_ESLEME.md`, `docs/WEB_MOBIL_API_ESLEME.md`.
- Puan, kota, yaş ve stok kuralları sunucu tarafındadır; uygulama yalnız ilerleme bildirir ve sunucu sonucunu gösterir.

## Bilinen eksikler

Ürün tarafındaki açık işler: `docs/MOBIL_EKSIKLER.md`. Derleme ve ortam notları:

- Analitik bağlı değil (`DebugAnalyticsService`; servis kararı bekliyor). Yakalanmamış hatalar canlı pakette kendi
  sunucumuza gider (`LiveCrashReporter` → `client-hatalari`; sunucuda `mobil` uygulaması tanınınca kaydedilir). Push (FCM) mobilde kurulu; APNs anahtarı ve sunucu yayını bekleniyor.
- Canlı kontenjan WebSocket yerine 30 sn yenileme.
- Cüzdana ekle (Apple / Google Wallet) yok, düğme çizilmez. Android SMS Retriever yok (SMS kodu yalnız demo kayıt akışında).
- `permission_handler` iOS'ta Podfile makroları gerektirir (ilk `pod install` sonrası `PERMISSION_SENSORS=1`).
- `permission_handler` bilerek `^12.0.1`'de sabit: 13.x'in Android tarafı (14.x) AGP 9 + Kotlin 2.3 + Gradle 9 ister;
  proje AGP 8.11 / Kotlin 2.2 / Gradle 8.14 kullanıyor. Android araç zinciri AGP 9'a geçince yükseltin.
- Harita karoları geçici olarak OpenStreetMap; üretimden önce kurumsal karo sunucusu gerekli.
- Uygulama simgesi ve açılış ekranı, uygulama içi logodaki koşan figürden üretildi (kurum onayı bekliyor). BU'AN ve
  BBB kurumsal logoları hâlâ tipografik / SVG yer tutucu.
