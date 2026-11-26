# Canlı API Eşlemesi — genclik.bursa.bel.tr ↔ Mobil Uygulama

`--dart-define=BACKEND=live` ile uygulama belediyenin gerçek sistemine bağlanır. Bu belge hangi mobil çağrının hangi
canlı uca gittiğini, eşlenemeyenleri ve backend ekibinden istenenleri tutar. Görev tanımı: `CANLI_API_ENTEGRASYON_PROMPT.md`.

## Mimari

- **Çekirdek:** `ApiConfig.backend` (mock | local | live), `ApiConfig.liveBaseUrl`, `LiveEndpoints` (tüm canlı yollar,
  `lib/core/network/live_endpoints.dart`), `LiveFeatures` (alan bayrakları), `DioClient(envelope: false)` (zarfsız gövde,
  `SayfaliSonuc` → `PageMeta`), `AppException.code` (RFC 9457 `kod`), `LiveTokenInterceptor` (bitişten 45 sn önce
  `auth/token-yenile`), `RefreshInterceptor` (401 → yenile, olmazsa oturum kapanır).
- **Kimlik:** yalnız Bursa Hesabı. `LiveAuthService`: `POST auth/bursa-hesap/baslat` → sistem tarayıcısı →
  `https://genclik.bursa.bel.tr/giris/donus?code&state` App Link ile uygulamaya döner (`AppLinksOidcBrowserFlow`) →
  `POST auth/bursa-hesap/callback` → `TokenYaniti` → `GET profil`. Çıkış: `POST auth/bursa-hesap/cikis` → merkez çıkış adresi.
  Giriş/kayıt ekranları canlıda `BursaHesapPanel` / `LiveRegisterView` gösterir; TC/OTP/MERNİS adımları gizlidir.
- **Uyarlayıcılar:** `lib/data/services/live/live_<alan>_service.dart` mevcut servis sınıfını genişletir, canlı DTO'yu
  `mappers/` ile mevcut freezed modele çevirir. Modeller, repository'ler, ViewModel'ler ve ekranlar değişmedi.
- **Bağlama:** `lib/core/di/modules/*` içinde `LiveFeatures.on(LiveDomain.x) ? LiveXService(sl<DioClient>(instanceName: liveInstance)) : XService(sl())`.
- **Mock'ta kalanlar:** BUAN, Fırsatlar, Kartım (üye QR), harita pinleri, hikâyeler, davet, fotoğraf raporu, oyunlar,
  ilgi alanları. Bu sekmeler canlı modda üstte "Demo verisi" şeridi taşır (`DemoBanner`, `MainShell`).
- **Testler:** `test/core/network/live_client_test.dart`, `test/data/services/live/*_live_test.dart` (fikstürler
  `assets/live_fixtures/**`, DTO kodundan üretilmiş, kişisel veri yok).

## Eşleme tablosu

Durum: **Eşlendi** = birebir; **Kısmen** = eksik alan/varsayım var; **Yok** = canlı karşılığı yok (mock ya da `live.yok`).

### Kimlik ve profil
| Mobil | Canlı | Durum |
|---|---|---|
| `AuthRepository.signInWithBursaHesap()` | `auth/bursa-hesap/baslat` → tarayıcı → `auth/bursa-hesap/callback {kod, durumToken, cihazTipi, cihazAdi}` | Eşlendi |
| `login/sendOtp/verifyOtp/verifyMernis/register/forgotPassword/parentConsent` | sunucuda 404 (`Kimlik:YalnizMerkeziGiris`) → `NotFoundException(code: kimlik.yalniz_merkezi_giris)` | Yok |
| token yenileme | `POST auth/token-yenile {refreshToken}` → `TokenYaniti` | Eşlendi |
| `ProfileService.me()` | `GET profil` (VatandasDto) → `UserProfile` (seviye/BUAN/seri varsayılan) | Eşlendi |
| `stats()` | `GET profil.kayitSayisi` → `eventsAttended`; diğer sayaçlar 0 | Kısmen |
| `preferences()/updatePreferences()` | `GET/PUT bildirim-tercihlerim` (kanal bazlı ↔ kategori bazlı) + `PUT profil/dil` | Kısmen |
| `children()` | `GET profil/cocuklar` | Eşlendi |
| `addChild()`, `updateContact()`, `verifyContact()`, `changePassword()`, `uploadAvatar()`, `requestDeletion()`, ilgi alanları | merkezde yönetilir → `live.yok`; ekranda "Bursa Hesabı'nda yönet" | Yok |
| `discountTypes()/discounts()/createDiscount()` | `GET indirimlerim`, `POST indirim/basvur {indirimId}` (tanım listesi ucu yok) | Kısmen |
| `uploadDiscountDocument()` | `POST dosya/yukle` → imzalı URL'e PUT → `POST dosya/{id}/tamamla` (varlikTipi INDIRIM) | Eşlendi |
| `logout()` | `AuthService.signOutRemote()` → `auth/bursa-hesap/cikis` | Eşlendi |
| `CouponService.wallet()/movements()/redeem()` | `GET bakiyem`, `GET kuponlarim`, `GET bakiye/hareketler`, `POST kupon/ekle {kod}` | Eşlendi |
| `CardService.*` (üye kartı, dönen QR, PIN) | karşılığı yok (`kayitlarim/{id}/qr` kayıt QR'ıdır) | Yok (mock) |

### Bildirim, destek, anket
| Mobil | Canlı | Durum |
|---|---|---|
| `NotificationService.list()` | `GET bildirimlerim` (kategori süzgeci istemcide, link yok) | Kısmen |
| `readAll()` | uç yok → okundu id'leri cihazda (`user.notifications.readIds`) | Kısmen |
| `SupportService.tickets()/submit()` | `GET ticket-kategorileri`, `GET ticketlarim`, `POST ticket`, ek → `dosya/yukle` (TICKET) | Eşlendi |
| `faq()` | uç yok → boş liste | Yok |
| anketler (`anket/bekleyenler`, `{id}`, `{id}/yanit`) | canlı uç var, mobilde ekran yok | — |

### Hizmetler, sepet, ödeme, başvurular
| Mobil | Canlı | Durum |
|---|---|---|
| `FacilityService.pools()` | `GET tesisler` (branşı "yüz…" olanlar) | Kısmen |
| `items(facilityId)` | `GET programlar?tesisId=` | Eşlendi |
| `sessions(itemId, from, to)` | `GET programlar/{id}/takvim?tarih=` + `GET programlar/{id}` + `GET profil` + `GET profil/cocuklar` | Eşlendi |
| `joinWaitlist()` | doğrudan uç yok (bekleme `rezervasyon/onayla {beklemeyeDus:true}`; teklifler `bekleme-teklifleri`) | Yok |
| `sportsCatalog()` | `GET spor-dallari` + `donemler` + `kategoriler` + `programlar?sadeceKayitAcik=true` | Kısmen |
| `tennisProducts()` | `GET programlar?sporDali=tenis` | Kısmen |
| `CartService.cart()/hold()/removeItem()/clear()` | `GET rezervasyon`, `POST rezervasyon {programId, cocukId?, beyanlar?}`, `DELETE rezervasyon/kalem/{id}` (clear = kalem kalem) | Kısmen (seansId gönderilmez) |
| `checkout()` | `POST rezervasyon/onayla {beklemeyeDus, bakiyeKullan}` + `Idempotency-Key` → ödeme gerekiyorsa `POST odeme/baslat {kayitId, redirectUri}` | Eşlendi (discountId yok) |
| `PaymentLauncher.open()` | dış tarayıcı + `GET odeme/{id}/durum` yoklaması (3 sn, 5 dk) | Eşlendi |
| `ApplicationService.list()/cancel()/ticket()` | `GET kayitlarim`, `POST kayitlarim/{id}/iptal`, `POST kayitlarim/{id}/qr` | Eşlendi |

### İçerik, etkinlik, yer, arama
| Mobil | Canlı | Durum |
|---|---|---|
| `HomeService.home()` | karma: mock `/home` + `icerik/anasayfa` (yoksa `icerik/duyurular`) + `programlar?tip=ETKINLIK&sadeceKayitAcik=true` + `tesisler` | Kısmen (banners/events/nearby canlı; wallet/tasks/league/stories/deals demo) |
| `EventService.feed()` | `GET kategoriler` (tip ETKINLIK) + `GET programlar?tip=ETKINLIK[&kategoriId]` (tarih süzgeci istemcide) | Eşlendi |
| `detail(id)` | `GET programlar/{id}` (katılımcı/kota/kapak varsayılan) | Kısmen |
| `apply(id)` | `POST rezervasyon {programId}` → `POST rezervasyon/onayla` (TAMAMLANDI→applied, KONTENJAN_DOLDU→waitlisted) | Kısmen (beyan/onay toplanmıyor) |
| `PlaceService.detail()/nearby()` | `GET tesisler/{slug}`, `GET tesisler` + istemci haversine | Kısmen |
| `SearchService.search()` | `programlar?arama=` + `tesisler?arama=` | Kısmen |
| `popular()`, `StoryService`, `MapService` | yok → boş / mock | Yok |

## Varsayımlar (`TODO(varsayım)` kodda)

Havuz = branşı "yüz" içeren tesis; yaş kuralları ve yüzme beyanı (`YUZME_BILEN`) sabit; rezerv süresi 5 dk ve bitiş
son yer-tut yanıtından; ödeme dönüş adresi `ApiConfig.paymentReturnUrl` (`/odeme/donus`); tenis = `sporDali=tenis`;
etkinlik kategorisi ada göre eşlenir; yer id = slug; bildirim kategorisi `olayKodu`'ndan sezgisel; destek türü
kategori adından; indirim belgesi `varlikId=hakId` ile bağlanır; profil sayaçları yalnız `kayitSayisi`; tercihler kanal
↔ kategori dönüşümü; çocuk listesi her girişte merkezden eşitlenir (`cocuklar/yenile` çağrılmıyor).

## Backend ekibine talepler (öncelik sırasıyla)

1. **Mobil OIDC dönüşü:** `/.well-known/assetlinks.json` (Android) ve `apple-app-site-association` (iOS) yayını; ya da
   `MerkeziKimlik` için ikinci `redirect_uri` (özel şema). Sanal POS dönüşü için de aynı (`/odeme/donus`).
2. **Test ortamına demo veri:** tesis, program (ETKINLIK dahil), dönem, duyuru; şu an listeler 0 kayıt.
3. Cihaz token ucu (FCM/APNs), bildirim okundu ucu, bildirimde hedef (deep link) bilgisi, SSS ucu.
4. `SepetDto`'ya `rezervasyonBitis` + sunucu saati; yer-tut gövdesinde `seansId`; `DELETE rezervasyon`.
5. `ProgramOzetDto`'ya `kategoriId/kategoriTipi`, `sporDaliSlug`; `KayitDto`'ya iade tutarı; medya URL sözleşmesi (`/depo/`).
6. Vatandaşa açık indirim tanımı listesi; profil sayaçları; `tesisler` için koordinat/çalışma saati/yakınımda ucu.
7. Program bazlı başvuru durumu (`programlar/{id}` içinde) ve birleşik arama ucu.
8. BUAN için hesap.bursa.bel.tr puan API'sine mobil erişim (ya da Gençlik Kulübü vekil ucu); Fırsatlar, harita, hikâye,
   üye kartı QR, fotoğraf raporu modülleri yeni geliştirme.
9. Test ortamında web derlemesi için CORS (yalnız test).

## Çalıştırma ve doğrulama

```bash
flutter run -d <android-cihaz> --dart-define=BACKEND=live
```

Doğrulanan: `flutter analyze` temiz; tüm testler yeşil (çekirdek + uyarlayıcı + mevcut ekran testleri). Canlı ortamda
uçtan uca giriş App Link doğrulaması (madde 1) ve demo veri (madde 2) gelmeden cihazda denenemedi; herkese açık uçlar
(`kategoriler`, `spor-dallari`, `diller`, `takvim`, `icerik/anasayfa`, boş `programlar`/`tesisler`) curl ile doğrulandı.
