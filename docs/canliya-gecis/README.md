# Canlıya Geçiş Kontrol Listesi — Gençlik Kulübü Mobil

Son güncelleme: 22 Ara 2026 · Mobil sürüm `1.1.0` (derleme numarası CI'dan) · Canlı veri sayımları 1 Ara 2026
Durum: ✅ tamam · ⏳ bekliyor · ❓ teyit edilmeli

**Sürüm 1.1.0** (çocuk profili, tek mağaza sürümü): çocuk profili (erişime göre menü, PIN'li sign-out, cihaz bağlama
kod/QR/ata, veli yönetim ekranları, hediye cüzdanı "Kimin puanıyla?"); çocuk 403 metinleri (`cocuk.veli_gerekli`,
`cocuk.izin_kapali`; sepet kupon denetimi dahil); GK 0.44 HTML alanları; banner görünümü; eğitim grubu alanları; SSS
kategorileri panelden; E2E/a11y testleri. Mağazaya çıkınca `mobil/surum.json` `enDusukSurum` GK oturumunca `1.1.0`'a
yükseltilir (önce değil: eski sürümler kilitlenir).

## 1. Mobil uygulama (kod) — mobil ekip
| | İş | Durum |
|---|---|---|
| ✅ | Varsayılan veri kaynağı canlı sistem; canlıda mock veri yok (boş durum tasarımları) | Tamam |
| ✅ | Fırsatlar, BU'AN (görevler, adım: Health Connect / Apple Sağlık), Kartım, harita, oyunlar ve hikâyeler canlıya bağlı | Tamam |
| ✅ | Ayarlar: telefon / e-posta değişikliği uygulamada doğrulama koduyla; parola ve biyometrik satırı canlıda yok | Tamam |
| ✅ | Tesis favorisi canlı uca (`favori`, `favorilerim`) bağlı; fırsat favorisi cihazda | Tamam |
| ✅ | Kayıt akışı: başvuru formu, grup, onay ve beyan gönderimi; açık onaylı bekleme listesi; Başvurularım'dan ödeme | Tamam |
| ✅ | Kartım `kartim/kod` ucuna bağlı (uç 2 Ara 2026'dan beri canlıda); uç hata verirse genel hata ekranı ("Tekrar dene") | Tamam |
| ✅ | Sürüm derlemesi canlıya bağlı (CI: `staging`/`prod` canlı, `dev` demo) | Tamam |
| ✅ | Google Play için App Bundle (`.aab`) CI'da üretiliyor (`prod`) | Tamam |
| ✅ | Sürüm kodu her CI çalıştırmasında artar (`--build-number=${{ github.run_number }}`) | Tamam |
| ✅ | Android sürüm imzası `android/key.properties` ile; yükleme anahtarı oluşturuldu | Tamam |
| ✅ | Android yedekleme kapalı (`allowBackup=false` + `data_extraction_rules.xml`); oturum anahtarı yedekten bozuk gelmez | Tamam |
| ✅ | Bursa Hesabı girişi uygulama içi pencerede (WebView); dönüş pencerede yakalanır, App Link / Universal Link yok (8 Ara 2026); sanal POS dönüşü 3D web görünümünde biter | Tamam · e-Devlet yönlendirmesi gerçek cihazda denenmeli |
| ✅ | Kullanılmayan izinler sürüm derlemesinden kaldırıldı (pedometer `ACTIVITY_RECOGNITION`, biyometrik); adım görevi Health Connect `READ_STEPS` / Apple Sağlık ile (Play'de Health Connect beyanı gerekir) | Tamam |
| ✅ | Uygulama simgesi, dönem ikonları ve açılış ekranı; kaynak kurum logosu `assets/branding/kaynak/` (22 Ara 2026; README → Marka görselleri) | Tamam |
| ✅ | iOS yalnız iPhone (`TARGETED_DEVICE_FAMILY = 1`); ihracat uyumu beyanı (`ITSAppUsesNonExemptEncryption = false`) | Tamam |
| ✅ | Zorunlu güncelleme ve bakım modu: açılışta `mobil/surum.json` okunur; dosya yoksa uygulama engellenmez | Tamam |
| ✅ | Güvenli depo: okuma hatası açılışı düşürmez (misafir açılır), yazma hatasında depo temizlenip yeniden denenir; iOS'ta yeniden kurulumda önceki kurulumun jetonları ilk açılışta silinir; iOS jeton erişimi `first_unlock_this_device` | Tamam · iOS cihazda denenecek |
| ✅ | Kartım ve Turnike QR'ında ekran kararmaz (uygulamanın kendi kanalı: Android `FLAG_KEEP_SCREEN_ON`, iOS `isIdleTimerDisabled`; `wakelock_plus` SDK çakışması yüzünden yok) | Tamam · iOS ilk Mac derlemesinde denenecek |
| ✅ | Arama kurs, havuz ve kiralama programlarını da bulur ("Kurs ve hizmetler") | Tamam |
| ✅ | Jeton yenileme kilitlenmesi giderildi (ayrı Dio, tek uçuş; reddedilen yenileme oturumu kapatır, ağ hatası kapatmaz) | Tamam · cihazda denenecek |
| ✅ | Uygulamada "Yakında" yazmaz (karar 11 Ara): canlıda karşılığı olmayan ya da okunamayan bölüm çizilmez, yolu Keşfet'e döner; kapalı uç genel hata ekranını gösterir. `YAKINDA` derleme ayarı ve `/yakinda` sayfası kaldırıldı | Tamam |
| ✅ | Dil seçimi (TR / EN) bağlı; arayüz cihazda saklanan dille açılır, sunucuya `profil/dil` yazılır | Tamam |
| ✅ | Hesap silme: KVKK talebi uygulama içinden destek kaydı olarak (site ile aynı yol) | Tamam |
| ✅ | "Takvime ekle" (`add_2_calendar`): Android izinsiz, iOS 17+ izinsiz, iOS 15–16 takvim izni (Info.plist metinleri eklendi) | Tamam · cihazda denenecek |
| ⏳ | Push (FCM) mobilde hazır (`--dart-define-from-file=push.prod.json`); APNs anahtarı ve sunucu yayını bekleniyor (ayrıntı `../PUSH_BILDIRIM.md`, yalnız yerelde) | Hesap + sunucu bekliyor |
| ⏳ | Çökme raporu: uygulama hataları kendi sunucumuza bildirir (`LiveCrashReporter` → `client-hatalari`) | Sunucuda `mobil` değerinin tanınması bekleniyor |
| ⏳ | GitHub depo sırları: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Bekliyor |
| ⏳ | Yükleme anahtarı + parolası kurumun güvenli alanında yedeklenecek | Bekliyor |

`ANDROID_KEYSTORE_BASE64` değeri için (PowerShell, proje klasöründe):
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path "android\app\upload-keystore.jks").Path)) | Set-Clipboard
```

## 2. Sunucu / web ekibi — ayrıntı `../BACKEND_EKIBI_TALEPLER.md` ("Canlıya geçiş — acil")
| | İş | Durum |
|---|---|---|
| ⏳ | Onay metinleri: KVKK, aydınlatma, gizlilik, kayıt şartları, sağlık beyanı | Canlıda 0 (1 Ara) |
| ⏳ | Tesis, dönem, program, etkinlik, duyuru verisi | 3 tesis, 1 program (kayda açık 0), duyuru 0 (1 Ara) |
| ⏳ | `mobil/surum.json` yayını (hazır dosya: `mobil/surum.json`; `magaza.ios` App Store adresi belli olunca) | Canlıda 404 (1 Ara) |
| ⏳ | Push: sunucu kodu backend `main`'de (25bbd7127, yayımlanmamış) → yayın + `.env` `FCM_SERVICE_ACCOUNT_JSON` | Bekliyor |
| ⏳ | İnceleme için test vatandaş hesabı (App Review / Play) | Bekliyor |
| ❓ | `MerkeziKimlik:RedirectUri` = `https://genclik.bursa.bel.tr/giris/donus` | Teyit |
| ⏳ | Mobil kanal: `HESAP_MOBIL_GIRIS_ENABLED=true` (`MerkeziKimlik:MobilRedirectUri` = `https://genclik.bursa.bel.tr/uygulama/giris-donus`) + hesap client'ında aynı `redirect_uri` (BU'AN adım / uygulama girişi bunu ister; yokken uygulama sitenin kanalıyla girer) | Bekliyor |
| ❓ | Üretim alanı `genclik.bursa.bel.tr` mi kalacak | Teyit |

## 3. Mağaza hesapları — mobil ekip / kurum
| | İş | Durum |
|---|---|---|
| ❓ | Google Play Console'da uygulama (`com.bbb.genclikkulubu`) | Teyit |
| ❓ | Apple Developer: App ID `com.bbb.genclikkulubu` (HealthKit ve Push Notifications açık) | Teyit |
| ⏳ | Apple Team ID (developer.apple.com → Membership, 10 karakter) → Xcode → Signing & Capabilities → Team | Bekliyor |
| ⏳ | Gizlilik politikası adresi: `https://genclik.bursa.bel.tr/yasal/gizlilik-politikasi` | GIZLILIK metni yayınlanınca açılır (1 Ara'da 404) |
| ✅ | Destek adresi (App Store): `https://genclik.bursa.bel.tr/iletisim` | Canlıda açık |
| ⏳ | Destek e-postası (Play zorunlu) | Kurumdan |
| ⏳ | Hesap silme adresi (Play zorunlu) — Bursa Hesabı'nın hesap silme sayfası | Teyit |
| ⏳ | Mağaza metinleri ve veri güvenliği formu — taslak: `magaza-metinleri.md` | Taslak hazır · ödeme ve veri satırları teyit |
| ✅ | Play simgesi (512), öne çıkan görsel (1024×500) ve 6 telefon ekran görüntüsü (`play_screenshots/`): `assets/branding/` | Hazır · kurum onayı ❓ |

## 4. Derleme ve test
1. Depo sırları eklenince CI `prod` işi imzalı `app-release.aab` üretir (Actions → çalıştırma → Artifacts → `aab-prod`).
   CI paketinde push kapalıdır (`push.prod.json` verilmiyor); push'lu paket yerelde
   `--dart-define-from-file=push.prod.json` ile derlenir.
2. Play Console → **İç test** kanalına yükle; iPhone için Mac'te Xcode ile arşivleyip **TestFlight**'a yükle.
3. Gerçek cihazda dene:
   - [ ] Bursa Hesabı ile giriş → uygulamaya dönüş
   - [ ] Havuz / spor okulu seçimi → başvuru bilgileri → ödeme → uygulamaya dönüş
   - [ ] Başvurularım: liste, iptal, ödeme, giriş QR'ı
   - [ ] Kartım: QR ve kısa kod
   - [ ] Fırsatlar: kod alma, kasada QR
   - [ ] BU'AN: görevler, adım izni (Health Connect / Apple Sağlık)
   - [ ] Harita ve konum izni
   - [ ] Bildirimler, destek talebi, indirim belgesi yükleme (kamera + galeri)
   - [ ] Push (sunucu yayını ve APNs'ten sonra): bildirime dokununca doğru ekran
   - [ ] Yasal metinlerin açılması
   - [ ] Tesis favorisi (giriş yapmışken)
   - [ ] Ayarlar → telefon / e-posta değişikliği (doğrulama kodu)
   - [ ] Uygulama simgesi ve açılış ekranı (açık / koyu tema)
4. Sorun yoksa üretim kanalına gönder.

Not: Geliştirici bilgisayarında tam derleme için Gradle ~8 GB bellek istiyor; derlemeyi CI'dan almak önerilir.
