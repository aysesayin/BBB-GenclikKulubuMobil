# Canlıya Geçiş Kontrol Listesi — Gençlik Kulübü Mobil

Son kontrol: 30 Kas 2026 · Backend v0.41.5 · Mobil sürüm `1.0.0+1`
Durum: ✅ tamam · ⏳ bekliyor · ❓ teyit edilmeli

## 1. Mobil uygulama (kod) — mobil ekip
| | İş | Durum |
|---|---|---|
| ✅ | Varsayılan veri kaynağı canlı sistem; canlıda mock veri yok ("Çok yakında" / boş durum tasarımları) | Tamam |
| ✅ | Canlıda karşılığı olmayan bölümler (Fırsatlar, Kartım, BUAN, harita, oyunlar, hikâyeler) "Çok yakında" | Tamam |
| ✅ | Ayarlar: iletişim / parola / hesap silme Bursa Hesabı'na yönlenir; biyometrik giriş kaldırıldı | Tamam |
| ✅ | Tesis favorisi canlı uca (`favori`, `favorilerim`) bağlı; arama fırsat ucuna hazır | Tamam |
| ✅ | Sürüm derlemesi canlıya bağlı (CI: `staging`/`prod` canlı, `dev` demo) | Tamam |
| ✅ | Google Play için App Bundle (`.aab`) CI'da üretiliyor (`prod`) | Tamam |
| ✅ | Android sürüm imzası `android/key.properties` ile; yükleme anahtarı oluşturuldu | Tamam |
| ✅ | App Link yalnız `/giris/donus` ve `/odeme/donus`; iOS entitlements hedefe bağlı | Tamam |
| ✅ | Kullanılmayan izinler sürüm derlemesinden kaldırıldı (adım sayar, biyometrik) | Tamam |
| ⏳ | Değişiklikler GitHub'a gönderilecek (push) | Bekliyor |
| ⏳ | GitHub depo sırları: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Bekliyor |
| ⏳ | Yükleme anahtarı + parolası kurumun güvenli alanında yedeklenecek | Bekliyor |

`ANDROID_KEYSTORE_BASE64` değeri için (PowerShell, proje klasöründe):
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path "android\app\upload-keystore.jks").Path)) | Set-Clipboard
```

## 2. Sunucu / web ekibi — ayrıntı `../BACKEND_EKIBI_TALEPLER.md` ("Canlıya geçiş — acil")
| | İş | Durum |
|---|---|---|
| ⏳ | `assetlinks.json` yayını (hazır dosya: `well-known/assetlinks.json`) | Canlıda 404 |
| ⏳ | `apple-app-site-association` yayını (hazır dosya; `TEAMID` doldurulacak) | Canlıda 404 |
| ⏳ | Onay metinleri: KVKK, aydınlatma, gizlilik, kayıt şartları, sağlık beyanı | Canlıda 0 |
| ⏳ | Tesis, dönem, program, etkinlik, duyuru verisi | Canlıda 0 |
| ❓ | `MerkeziKimlik:RedirectUri` = `https://genclik.bursa.bel.tr/giris/donus` | Teyit |
| ❓ | Üretim alanı `genclik.bursa.bel.tr` mi kalacak | Teyit |

## 3. Mağaza hesapları — mobil ekip / kurum
| | İş | Durum |
|---|---|---|
| ❓ | Google Play Console'da uygulama (`com.bbb_genclik_kulubu_app`) | Teyit |
| ⏳ | Play → Kurulum → Uygulama imzalama SHA-256'sını sunucu ekibine ilet (`assetlinks.json`'a 2. parmak izi) | Play kurulumundan sonra |
| ❓ | Apple Developer: App ID `com.bbbGenclikKulubuApp` + **Associated Domains** açık | Teyit |
| ⏳ | Apple Team ID'yi sunucu ekibine ilet (`apple-app-site-association`) | Bekliyor |
| ⏳ | Gizlilik politikası adresi (herkese açık web sayfası) | Onay metinleri yayınlanınca |
| ⏳ | Hesap silme adresi (Play zorunlu) — Bursa Hesabı'nın hesap silme sayfası | Teyit |
| ⏳ | Mağaza metinleri ve veri güvenliği formu — taslak: `magaza-metinleri.md` | Taslak hazır |

## 4. Derleme ve test
1. Depo sırları eklenince CI `prod` işi imzalı `app-release.aab` üretir (Actions → çalıştırma → Artifacts → `aab-prod`).
2. Play Console → **İç test** kanalına yükle; iPhone için Mac'te Xcode ile arşivleyip **TestFlight**'a yükle.
3. Gerçek cihazda dene:
   - [ ] Bursa Hesabı ile giriş → uygulamaya dönüş
   - [ ] Havuz / spor okulu seçimi → sepet → ödeme → uygulamaya dönüş
   - [ ] Başvurularım: liste, iptal, giriş QR'ı
   - [ ] Bildirimler, destek talebi, indirim belgesi yükleme (kamera + galeri)
   - [ ] Yasal metinlerin açılması
   - [ ] Tesis favorisi (giriş yapmışken)
   - [ ] Ayarlar → Bursa Hesabı bağlantıları
4. Sorun yoksa üretim kanalına gönder.

Not: Geliştirici bilgisayarında tam derleme için Gradle ~8 GB bellek istiyor; derlemeyi CI'dan almak önerilir.
