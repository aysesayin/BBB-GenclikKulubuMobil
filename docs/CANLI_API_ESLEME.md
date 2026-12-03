# Canlı API Eşlemesi — genclik.bursa.bel.tr ↔ Mobil Uygulama

Uygulama varsayılan olarak (`BACKEND=live`) belediyenin gerçek sistemine bağlanır; mock yalnız `BACKEND=mock` ile açılır. Bu belge hangi mobil çağrının hangi
canlı uca gittiğini, eşlenemeyenleri ve backend ekibinden istenenleri tutar.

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
- **Mock yok:** Canlı modda `MockInterceptor` hiçbir mock dosyası sunmaz; karşılığı olmayan her istek
  `UnavailableException` (`live.yok`) döner ve `ErrorStateView` bunu "Çok yakında" (`ComingSoonState`) olarak çizer.
- **Karşılığı olmayan bölümler:** BUAN, Fırsatlar, QR okut (BUAN check-in), hikâyeler, oyunlar. Keşfet'te bunlar
  tasarımdaki yerinde "Yakında" kartı/rozetiyle durur (`HomeFeed.soon`, `HomeSoonSection`). Kartım `kartim/kod` ucuna
  bağlı (2 Ara 2026'da canlıda açık); uç yokken (404) "Çok yakında" gösterir. Harita canlıda tesis koordinatlarından.
  Sekme kökleri yerinde, alt sayfalar `/yakinda` üzerinden `ComingSoonPage` gösterir (`Routes.isLiveUnavailable`,
  `app_router` yönlendirmesi). İlgi alanları adımı ve BUAN tanıtım hikâyesi atlanır (`/interests` → `/register`,
  `/onboarding` → `/welcome`); bonus rozetleri, "500 BUAN kap" metni ve profil lig/rozet kartı gizlenir. Profildeki
  ve Keşfet'teki "Anketler" canlıda program memnuniyet anketlerine açılır (mock tasarımda "Cevapla Kazan" quiz'i).
- **Uygulama yapılandırması:** `LiveAppService` — `/app/config` yerine sabit (bakım yok, bonus 0); yasal metinler
  `GET onay-metinleri` içinden türe göre (KVKK, AYDINLATMA, GIZLILIK, KAYIT_SARTLARI, SAGLIK_BEYANI).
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
| `addChild()`, `updateContact()`, `verifyContact()`, `changePassword()`, `uploadAvatar()`, `requestDeletion()`, ilgi alanları | merkezde yönetilir → `live.yok`. Ekranda: Ayarlar'da telefon / e-posta / parola satırları ve "Hesabımı Bursa Hesabı'nda sil" hesap.bursa.bel.tr'yi açar (`openBursaHesap`); biyometrik giriş satırı yok (giriş OIDC); avatar düzenleme yok, ad-soyad baş harfleri gösterilir; çocuk ekleme kartı Bursa Hesabı'na yönlendirir | Yok (yönlendirme) |
| `discountTypes()/discounts()/createDiscount()` | `GET indirimlerim`, `POST indirim/basvur {indirimId}` (tanım listesi ucu yok) | Kısmen |
| `uploadDiscountDocument()` | `POST dosya/yukle` → imzalı URL'e PUT → `POST dosya/{id}/tamamla` (varlikTipi INDIRIM) | Eşlendi |
| `logout()` | `AuthService.signOutRemote()` → `auth/bursa-hesap/cikis` | Eşlendi |
| `CouponService.wallet()/movements()/redeem()` | `GET bakiyem`, `GET kuponlarim`, `GET bakiye/hareketler`, `POST kupon/ekle {kod}` | Eşlendi |
| `CardService.card()/token()` | `GET profil` (kart yüzü) + `POST kartim/kod` (QR + kısa kod) **[yayında değil]** → 404'te "Çok yakında" | Kısmen (uç bekleniyor) |

### Bildirim, destek, anket
| Mobil | Canlı | Durum |
|---|---|---|
| `NotificationService.list()` | `GET bildirimlerim` (kategori süzgeci istemcide; `hedefTipi/hedefId` → `AppLink`: PROGRAM→event, KAYIT/ODEME→applications, TICKET→support, ANKET→anket listesi; hedef alanları **[yayında değil]** → link yok) | Kısmen |
| `readAll()` | `POST bildirimlerim/okundu {bildirimIdler: []}`; tek bildirim `POST bildirimlerim/{id}/okundu`. Uç 404 ise (henüz yayında değil) okundu id'leri cihazda (`user.notifications.readIds`). Okundu uçları **[yayında değil]** | Kısmen (bugün yerel) |
| cihaz push token | `POST/DELETE cihazlar/token` **[yayında değil]** → `LiveDeviceService` (FCM/APNs yok → DI'ya bağlı değil) | Hazır (bağlanmadı) |
| `SupportService.tickets()/submit()` | `GET ticket-kategorileri`, `GET ticketlarim`, `POST ticket`, ek → `dosya/yukle` (TICKET) | Eşlendi |
| `faq()` | uç yok → boş liste | Yok |
| `SurveyService.pending()/form()/submit()` (`LiveSurveyService`) | `GET anket/bekleyenler` (yalnız şu an yanıtlanabilenler), `GET anket/{gonderimId}`, `POST anket/{gonderimId}/yanit {yanitlar: [{soruId, puan?, metin?}]}`. Tipler: PUAN_1_5 → `puan` 1–5, EVET_HAYIR → `metin` "EVET"/"HAYIR", SECIM → seçeneğin kendisi, ACIK_UCLU → `metin` (sunucu 1000 karakterde keser). Yalnız doldurulan sorular gider (boş alan sunucuda 500 verir); hata 422. Ekran: Profil › Anketler (liste + form, `/profil/anketler/{id}`), Keşfet "Anketler" kısayolu; "N açık" rozeti `stats().openSurveys` (bekleyen sayısı). BU'AN ödülü ve sonuç yüzdeleri yok (site ile aynı) | Eşlendi |

### Hizmetler, sepet, ödeme, başvurular
| Mobil | Canlı | Durum |
|---|---|---|
| `FacilityService.pools()` | `GET tesisler` (branşı "yüz…" olanlar) | Kısmen |
| `items(facilityId)` | `GET programlar?tesisId=` | Eşlendi |
| `sessions(itemId, from, to)` | `GET programlar/{id}/takvim?tarih=` + `GET programlar/{id}` + `GET profil` + `GET profil/cocuklar` | Eşlendi |
| `joinWaitlist()` | doğrudan uç yok (bekleme `rezervasyon/onayla {beklemeyeDus:true}`; teklifler `bekleme-teklifleri`) | Yok |
| `sportsCatalog()` | `GET spor-dallari` + `donemler` + `kategoriler` + `programlar?sadeceKayitAcik=true` | Kısmen |
| `tennisProducts()` | `GET programlar?sporDali=tenis` | Kısmen |
| `CartService.cart()/hold()/removeItem()/clear()` | `GET rezervasyon` (`rezervasyonBitis` → expiresAt, `sunucuZamani` → serverTime; alan yoksa son yer-tut yanıtı), `POST rezervasyon {programId, cocukId?, beyanlar?}`, `DELETE rezervasyon/kalem/{id}`, clear = `DELETE rezervasyon` (404/405 → kalem kalem). `rezervasyonBitis`/`sunucuZamani`/`DELETE rezervasyon` **[yayında değil]** | Kısmen (seansId gönderilmez) |
| `checkout()` | `POST rezervasyon/onayla {beklemeyeDus, bakiyeKullan}` + `Idempotency-Key` → ödeme gerekiyorsa `POST odeme/baslat {kayitId, redirectUri}` | Eşlendi (discountId yok) |
| `PaymentLauncher.open()` | dış tarayıcı + `GET odeme/{id}/durum` yoklaması (3 sn, 5 dk) | Eşlendi |
| `ApplicationService.list()/cancel()/ticket()` | `GET kayitlarim`, `POST kayitlarim/{id}/iptal`, `POST kayitlarim/{id}/qr` | Eşlendi |

### İçerik, etkinlik, yer, arama
| Mobil | Canlı | Durum |
|---|---|---|
| `HomeService.home()` | yalnız canlı: `icerik/anasayfa` (yoksa `icerik/duyurular`; öğe `baglanti`'sı uygulama ekranına ya da sitedeki sayfaya) + `programlar?tip=ETKINLIK&sadeceKayitAcik=true` (`kategoriTipi` süzgeci) + `tesisler` (izinli konum varsa en yakın koordinatlı tesis + mesafe) + tasarımdaki 8 kısayol (Gençlik Merkezleri → adı eşleşen tesis); ad oturumdan, okunmamış sayısı `bildirimlerim`'den. Cüzdan/görev/lig/hikâye/fırsat backend'de yok → `soon` ("Yakında" kartı); içerik yoksa "burası sakin" kartı | Eşlendi |
| `EventService.feed()` | `GET kategoriler` (tip ETKINLIK) + `GET programlar?tip=ETKINLIK[&kategoriId]` (tarih süzgeci istemcide; kategori kimliği `kategoriId`, yoksa ad eşlemesi; `kategoriTipi != ETKINLIK` elenir; `kategoriId/kategoriTipi` **[yayında değil]** → bugün ad eşlemesi) | Eşlendi |
| `detail(id)` | `GET programlar/{id}` (`basvuruDurumu` → applicationStatus: SEPETTE/BEKLEMEDE/ONAYLANDI→applied, BEKLEME_LISTESI→waitlisted, YOK/IPTAL→none — **[yayında değil]**, bugün hep none; `tesisSlug` → placeId (yayında); katılımcı/kota/kapak varsayılan) | Kısmen |
| `apply(id)` | `POST rezervasyon {programId}` → `POST rezervasyon/onayla` (TAMAMLANDI→applied, KONTENJAN_DOLDU→waitlisted) | Kısmen (beyan/onay toplanmıyor) |
| `PlaceService.toggleFavorite()` | `GET favorilerim?hedefTipi=TESIS` (detayda, yalnız girişliyken) + `POST favori {hedefTipi: TESIS, hedefId: guid}` → `{basarili, favoride}`; slug → GUID detay yanıtından | Eşlendi |
| `PlaceService.detail()/nearby()` | `GET tesisler/{slug}`, `GET tesisler/yakinimda?enlem&boylam&yaricapKm=25` (`uzaklikMetre`) **[yayında değil]**; 404 → `GET tesisler` + istemci haversine | Kısmen (bugün haversine) |
| `PlaceDetail.contacts` (tesis detayı "İletişim") | `TesisDetayDto.iletisim [{tur, etiket, deger}]` (panel sırası; tür TELEFON/CEP/FAKS/EPOSTA/WEB/WHATSAPP/DIGER). Bağlantı sitedeki kuralla (`panel/shared/iletisim`): telefon/cep → `tel:`, e-posta → `mailto:`, web → yalnız https, WhatsApp → `wa.me/90…`; faks ve diğer düz metin. Etiket yoksa tür adı yazılır; liste boşsa bölüm çizilmez | Eşlendi |
| `SearchService.search()` | `programlar?arama=` (`kategoriTipi` süzgeci) + `tesisler?arama=` + fırsatlar `GET opportunities` **[yayında değil]** (web sitesiyle aynı uç; `{items\|kayitlar}`, başlık/marka istemcide süzülür; 404 → fırsat sonucu boş) | Kısmen |
| etkinlik paylaşımı | `https://genclik.bursa.bel.tr/etkinlikler` (sitede etkinlik detay sayfası yok; metin etkinlik adını taşır) | Kısmen |
| `MapService.pins()` (`LiveMapService`) | "Yerler" katmanı `tesisler`'in koordinatlı kayıtlarından; etkinlik/fırsat katmanı boş | Kısmen |
| `popular()`, `StoryService` | yok → boş / mock | Yok |

## Varsayımlar (`TODO(varsayım)` kodda)

Havuz = branşı "yüz" içeren tesis; yaş kuralları ve yüzme beyanı (`YUZME_BILEN`) sabit; rezerv süresi 5 dk, bitiş
`SepetDto.rezervasyonBitis` (eski sunucuda son yer-tut yanıtı); ödeme dönüş adresi `ApiConfig.paymentReturnUrl`
(`/odeme/donus`); tenis = `sporDali=tenis`; etkinlik kategorisi `kategoriId` (eski sunucuda ada göre); yer id = slug;
yakınımda yarıçapı 25 km; bildirim kategorisi `olayKodu`'ndan sezgisel; destek türü
kategori adından; indirim belgesi `varlikId=hakId` ile bağlanır; profil sayaçları yalnız `kayitSayisi`; tercihler kanal
↔ kategori dönüşümü; çocuk listesi her girişte merkezden eşitlenir (`cocuklar/yenile` çağrılmıyor).

## Backend ekibine talepler (öncelik sırasıyla)

1. **Mobil OIDC dönüşü:** `/.well-known/assetlinks.json` (Android) ve `apple-app-site-association` (iOS) yayını; ya da
   `MerkeziKimlik` için ikinci `redirect_uri` (özel şema). Sanal POS dönüşü için de aynı (`/odeme/donus`).
2. **Test ortamına demo veri:** tesis, program (ETKINLIK dahil), dönem, duyuru; şu an listeler 0 kayıt.
3. Cihaz token ucu (`cihazlar/token`), bildirim okundu ucu (`bildirimlerim/okundu`, `bildirimlerim/{id}/okundu`),
   bildirimde hedef (`hedefTipi/hedefId`), SSS ucu. **Mobil hazır** (404 → yerel işaretleme); backend'de yok.
4. `SepetDto`'ya `rezervasyonBitis` + `sunucuZamani`; `DELETE rezervasyon`; yer-tut gövdesinde `seansId`. **Mobil hazır**
   (404/405 → kalem kalem); backend'de yerel çalışma kopyasında var, GitHub'a gönderilmedi.
5. `ProgramOzetDto`'ya `kategoriId/kategoriTipi`, `sporDaliSlug`; `KayitDto`'ya iade tutarı; medya URL sözleşmesi
   (`/depo/`). **Mobil hazır** (alan yoksa ad eşlemesi). `ProgramDetayDto.tesisSlug` yayında.
6. Vatandaşa açık indirim tanımı listesi; profil sayaçları; `tesisler` için çalışma saati; `tesisler/yakinimda`.
   **Yakınımda için mobil hazır** (404 → haversine); backend'de sorgu yazılmış ama controller yolu yok.
7. Program bazlı başvuru durumu (`programlar/{id}` içinde `basvuruDurumu`) ve birleşik arama ucu. **Başvuru durumu için
   mobil hazır** (alan yoksa none); backend'de yerel çalışma kopyasında var, GitHub'a gönderilmedi.
8. BUAN için hesap.bursa.bel.tr puan API'sine mobil erişim (ya da Gençlik Kulübü vekil ucu); Fırsatlar, harita, hikâye,
   üye kartı QR, fotoğraf raporu modülleri yeni geliştirme.
9. Test ortamında web derlemesi için CORS (yalnız test).

**Yayın durumu (26 Kas 2026, backend v0.32.2 ve canlı sunucu ile doğrulandı):** v0.30.1 → v0.32.2 arasında uç, alan,
enum ya da hata kodu değişmedi (yalnız metin/terim, SMTP, panel). Madde 3–7'deki uçlar ve alanlar canlıda yok
(`tesisler/yakinimda`, `bildirimlerim/okundu`, `cihazlar/token` → 404). Mobil bunları ileriye dönük destekler:
uyarlayıcılar 404 (sepet için 405 de) aldığında ya da alan gelmediğinde eski davranışa döner;
`test/data/services/live/backend_v2_live_test.dart` her iki yolu da doğrular. `LiveEndpoints`'te bu uçlar
`[yayında değil]` diye işaretli; v0.32.2'de olup mobilin henüz kullanmadığı vatandaş uçları (`profil/yetkilerim`,
`degerlendirme/{id}/begen|bildir`, `telafi/{id}/iptal`, `icerik/kategoriler`, `aktif-dil/metin/{anahtar}`) listeye eklendi.

## Çalıştırma ve doğrulama

```bash
flutter run -d <android-cihaz> --dart-define=BACKEND=live
```

Doğrulanan: `flutter analyze` temiz; tüm testler yeşil (çekirdek + uyarlayıcı + mevcut ekran testleri). Canlı ortamda
uçtan uca giriş App Link doğrulaması (madde 1) ve demo veri (madde 2) gelmeden cihazda denenemedi; herkese açık uçlar
(`kategoriler`, `spor-dallari`, `diller`, `takvim`, `icerik/anasayfa`, boş `programlar`/`tesisler`) curl ile doğrulandı.
