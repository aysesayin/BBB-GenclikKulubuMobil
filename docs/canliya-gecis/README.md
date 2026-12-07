# Canlıya Geçiş Kontrol Listesi — Gençlik Kulübü Mobil

Son kontrol: 1 Ara 2026 · Backend v0.41.5 · Mobil sürüm `1.0.0` (derleme numarası CI'dan)
Durum: ✅ tamam · ⏳ bekliyor · ❓ teyit edilmeli

## 1. Mobil uygulama (kod) — mobil ekip
| | İş | Durum |
|---|---|---|
| ✅ | Varsayılan veri kaynağı canlı sistem; canlıda mock veri yok ("Çok yakında" / boş durum tasarımları) | Tamam |
| ✅ | Canlıda karşılığı olmayan bölümler (Fırsatlar, BUAN, harita, oyunlar, hikâyeler) "Çok yakında" | Tamam |
| ✅ | Ayarlar: iletişim / parola / hesap silme Bursa Hesabı'na yönlenir; biyometrik giriş kaldırıldı | Tamam |
| ✅ | Tesis favorisi canlı uca (`favori`, `favorilerim`) bağlı; arama fırsat ucuna hazır | Tamam |
| ✅ | Kayıt akışı: başvuru formu, grup, onay ve beyan gönderimi; açık onaylı bekleme listesi; Başvurularım'dan ödeme | Tamam |
| ✅ | Kartım `kartim/kod` ucuna bağlı; uç canlıda yokken (1 Ara: 404) "Çok yakında" gösterir, uç yayınlanınca güncelleme gerekmeden açılır | Tamam · uç bekleniyor |
| ✅ | Sürüm derlemesi canlıya bağlı (CI: `staging`/`prod` canlı, `dev` demo) | Tamam |
| ✅ | Google Play için App Bundle (`.aab`) CI'da üretiliyor (`prod`) | Tamam |
| ✅ | Sürüm kodu her CI çalıştırmasında artar (`--build-number=${{ github.run_number }}`) | Tamam |
| ✅ | Android sürüm imzası `android/key.properties` ile; yükleme anahtarı oluşturuldu | Tamam |
| ✅ | Android yedekleme kapalı (`allowBackup=false` + `data_extraction_rules.xml`); oturum anahtarı yedekten bozuk gelmez | Tamam |
| ✅ | App Link yalnız `/uygulama/giris-donus` (mobil kanal) ve `/giris/donus` (sanal POS dönüşü 3D web görünümünde biter, App Link'te yok); iOS entitlements hedefe bağlı | Tamam |
| ✅ | Kullanılmayan izinler sürüm derlemesinden kaldırıldı (adım sayar, biyometrik) | Tamam |
| ✅ | Uygulama simgesi ve açılış ekranı; kaynak `assets/branding/logo_mark.svg` (README → Marka görselleri) | Tamam · kurum onayı ❓ |
| ✅ | iOS yalnız iPhone (`TARGETED_DEVICE_FAMILY = 1`); ihracat uyumu beyanı (`ITSAppUsesNonExemptEncryption = false`) | Tamam |
| ✅ | Zorunlu güncelleme ve bakım modu: açılışta `mobil/surum.json` okunur; dosya yoksa uygulama engellenmez | Tamam |
| ✅ | Güvenli depo: okuma hatası açılışı düşürmez (misafir açılır), yazma hatasında depo temizlenip yeniden denenir; iOS'ta yeniden kurulumda önceki kurulumun jetonları ilk açılışta silinir; iOS jeton erişimi `first_unlock_this_device` | Tamam · iOS cihazda denenecek |
| ✅ | Kartım ve Turnike QR'ında ekran kararmaz (uygulamanın kendi kanalı: Android `FLAG_KEEP_SCREEN_ON`, iOS `isIdleTimerDisabled`; `wakelock_plus` SDK çakışması yüzünden yok) | Tamam · iOS ilk Mac derlemesinde denenecek |
| ✅ | Arama kurs, havuz ve kiralama programlarını da bulur ("Kurs ve hizmetler") | Tamam |
| ✅ | Jeton yenileme kilitlenmesi giderildi (ayrı Dio, tek uçuş; reddedilen yenileme oturumu kapatır, ağ hatası kapatmaz) | Tamam · cihazda denenecek |
| ✅ | "Yakında" yer tutucuları için derleme ayarı: varsayılan gizli (Keşfet kartları, Fırsatlar / BUAN sekmeleri, harita fırsat katmanı, bildirimlerde "Kazan" çizilmez); `--dart-define=YAKINDA=true` ile görünür. Karar (3 Ara): varsayılan gizle | Tamam |
| ✅ | Dil seçimi (TR / EN) bağlı; arayüz cihazda saklanan dille açılır, sunucuya `profil/dil` yazılır | Tamam |
| ✅ | Hesap silme: KVKK talebi uygulama içinden destek kaydı olarak (site ile aynı yol) | Tamam |
| ✅ | "Takvime ekle" (`add_2_calendar`): Android izinsiz, iOS 17+ izinsiz, iOS 15–16 takvim izni (Info.plist metinleri eklendi) | Tamam · cihazda denenecek |
| ⏳ | Giriş penceresi uygulama içinde (iOS ASWebAuthenticationSession, Android Custom Tabs): Bursa Hesabı'nda özel şemalı ikinci dönüş adresi gerekiyor (sunucu talebi 1.2); bugün dış tarayıcı | Sunucu + karar bekliyor |
| ⏳ | Çökme raporu: hata yakalayıcılar hazır (`CrashReporter`); servis (Crashlytics ya da Sentry) ve hesabı | Karar bekliyor |
| ⏳ | Değişiklikler commit'lenip GitHub'a gönderilecek | Bekliyor |
| ⏳ | GitHub depo sırları: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Bekliyor |
| ⏳ | Yükleme anahtarı + parolası kurumun güvenli alanında yedeklenecek | Bekliyor |

`ANDROID_KEYSTORE_BASE64` değeri için (PowerShell, proje klasöründe):
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path "android\app\upload-keystore.jks").Path)) | Set-Clipboard
```

## 2. Sunucu / web ekibi — ayrıntı `../BACKEND_EKIBI_TALEPLER.md` ("Canlıya geçiş — acil")
| | İş | Durum (1 Ara 2026) |
|---|---|---|
| ⏳ | `assetlinks.json` yayını (hazır dosya: `well-known/assetlinks.json`) | Canlıda 404 |
| ⏳ | `apple-app-site-association` yayını (hazır dosya; `TEAMID` doldurulacak) | Canlıda 404 |
| ⏳ | Onay metinleri: KVKK, aydınlatma, gizlilik, kayıt şartları, sağlık beyanı | Canlıda 0 |
| ⏳ | Tesis, dönem, program, etkinlik, duyuru verisi | 3 tesis, 1 program (kayda açık 0), duyuru 0 |
| ⏳ | `kartim/kod` ucunun canlıya alınması (kaynakta var, canlıda 404) | Bekliyor |
| ⏳ | `mobil/surum.json` yayını (hazır dosya: `mobil/surum.json`; `magaza.ios` App Store adresi belli olunca) | Canlıda 404 |
| ⏳ | İnceleme için test vatandaş hesabı (App Review / Play) | Bekliyor |
| ❓ | `MerkeziKimlik:RedirectUri` = `https://genclik.bursa.bel.tr/giris/donus` | Teyit |
| ⏳ | Mobil kanal: `MerkeziKimlik:MobilRedirectUri` = `https://genclik.bursa.bel.tr/uygulama/giris-donus` + hesap client'ında aynı `redirect_uri` + AASA'da yol (BU'AN adım / uygulama girişi bunu ister; yokken uygulama sitenin kanalıyla girer) | Bekliyor |
| ❓ | Üretim alanı `genclik.bursa.bel.tr` mi kalacak | Teyit |

## 3. Mağaza hesapları — mobil ekip / kurum
| | İş | Durum |
|---|---|---|
| ❓ | Google Play Console'da uygulama (`com.bbb_genclik_kulubu_app`) | Teyit |
| ⏳ | Play → Kurulum → Uygulama imzalama SHA-256'sını sunucu ekibine ilet (`assetlinks.json`'a 2. parmak izi) | Play kurulumundan sonra |
| ❓ | Apple Developer: App ID `com.bbbGenclikKulubuApp` + **Associated Domains** açık | Teyit |
| ⏳ | Apple Team ID (developer.apple.com → Membership, 10 karakter) → AASA'daki `TEAMID` ve Xcode → Signing & Capabilities → Team | Bekliyor |
| ⏳ | Gizlilik politikası adresi: `https://genclik.bursa.bel.tr/yasal/gizlilik-politikasi` | GIZLILIK metni yayınlanınca açılır (bugün 404) |
| ✅ | Destek adresi (App Store): `https://genclik.bursa.bel.tr/iletisim` | Canlıda açık |
| ⏳ | Destek e-postası (Play zorunlu) | Kurumdan |
| ⏳ | Hesap silme adresi (Play zorunlu) — Bursa Hesabı'nın hesap silme sayfası | Teyit |
| ⏳ | Mağaza metinleri ve veri güvenliği formu — taslak: `magaza-metinleri.md` | Taslak hazır |
| ✅ | Play simgesi (512) ve öne çıkan görsel (1024×500): `assets/branding/` | Hazır · kurum onayı ❓ |

## 4. Derleme ve test
1. Depo sırları eklenince CI `prod` işi imzalı `app-release.aab` üretir (Actions → çalıştırma → Artifacts → `aab-prod`).
2. Play Console → **İç test** kanalına yükle; iPhone için Mac'te Xcode ile arşivleyip **TestFlight**'a yükle.
3. Gerçek cihazda dene:
   - [ ] Bursa Hesabı ile giriş → uygulamaya dönüş
   - [ ] Havuz / spor okulu seçimi → başvuru bilgileri → ödeme → uygulamaya dönüş
   - [ ] Başvurularım: liste, iptal, ödeme, giriş QR'ı
   - [ ] Kartım: QR ve kısa kod (uç canlıya alındıktan sonra)
   - [ ] Bildirimler, destek talebi, indirim belgesi yükleme (kamera + galeri)
   - [ ] Yasal metinlerin açılması
   - [ ] Tesis favorisi (giriş yapmışken)
   - [ ] Ayarlar → Bursa Hesabı bağlantıları
   - [ ] Uygulama simgesi ve açılış ekranı (açık / koyu tema)
4. Sorun yoksa üretim kanalına gönder.

Not: Geliştirici bilgisayarında tam derleme için Gradle ~8 GB bellek istiyor; derlemeyi CI'dan almak önerilir.
