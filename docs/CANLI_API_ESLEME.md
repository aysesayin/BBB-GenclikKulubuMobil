# Canlı API Eşlemesi — genclik.bursa.bel.tr ↔ Mobil Uygulama

Uygulama varsayılan olarak (`BACKEND=live`) belediyenin gerçek sistemine bağlanır; mock yalnız `BACKEND=mock` ile açılır. Bu belge hangi mobil çağrının hangi
canlı uca gittiğini, eşlenemeyenleri ve backend ekibinden istenenleri tutar.

## Mimari

- **Çekirdek:** `ApiConfig.backend` (mock | local | live), `ApiConfig.liveBaseUrl`, `LiveEndpoints` (tüm canlı yollar,
  `lib/core/network/live_endpoints.dart`), `LiveFeatures` (alan bayrakları), `DioClient(envelope: false)` (zarfsız gövde,
  `SayfaliSonuc` → `PageMeta`), `AppException.code` (RFC 9457 `kod`), `createLiveDio` (önleyici sırası),
  `TokenRefresher` (yenileme ayrı, önleyicisiz Dio ile ve tek uçuş; sunucu jetonu döndürür), `LiveTokenInterceptor`
  (bitişten 45 sn önce yenile), `RefreshInterceptor` (401 → yenile ve bir kez tekrarla). Sunucu yenilemeyi reddederse
  (4xx) oturum kapanır; ağ / 5xx hatasında oturum korunur. `Accept-Language` uygulamanın arayüz dilidir
  (`LocaleController`).
- **Kimlik:** yalnız Bursa Hesabı. `LiveAuthService`: `POST auth/bursa-hesap/baslat {kayit, mobil: true}` → uygulama içi
  pencere (WebView, `OidcLoginPage`); pencere `https://genclik.bursa.bel.tr/uygulama/giris-donus?code&state` gidişini sayfa
  yüklenmeden yakalar, `code`/`state`'i okur ve kapanır (`WebViewOidcBrowserFlow`; token `kanal=MOBIL`). App Link yok;
  pencere kapatılırsa giriş iptal olur, çıkışta pencere çerezleri silinir. Sunucu 422 `merkezi_kimlik.mobil_kapali` derse aynı tur `mobil: false`
  ile sitenin `/giris/donus`'üne döner (aynı pencerede yakalanır) (web kanalı; BU'AN mobil uçları 403) →
  `POST auth/bursa-hesap/callback` → `TokenYaniti` → `GET profil`. Çıkış: `POST auth/bursa-hesap/cikis` → merkez çıkış adresi.
  Giriş/kayıt ekranları canlıda `BursaHesapPanel` / `LiveRegisterView` gösterir; TC/OTP/MERNİS adımları gizlidir.
- **Uyarlayıcılar:** `lib/data/services/live/live_<alan>_service.dart` mevcut servis sınıfını genişletir, canlı DTO'yu
  `mappers/` ile mevcut freezed modele çevirir. Modeller, repository'ler, ViewModel'ler ve ekranlar değişmedi.
- **Bağlama:** `lib/core/di/modules/*` içinde `LiveFeatures.on(LiveDomain.x) ? LiveXService(sl<DioClient>(instanceName: liveInstance)) : XService(sl())`.
- **Mock yok:** Canlı modda `MockInterceptor` hiçbir mock dosyası sunmaz; karşılığı olmayan her istek
  `UnavailableException` (`live.yok`) döner; ekran bölümü çizmez ya da geri döner (`LeaveWhenUnavailable`), tam sayfada
  `ErrorStateView` genel hata metniyle "Tekrar dene" gösterir. Uygulamada "Yakında" yazmaz (karar 11 Ara 2026).
- **Karşılığı olmayan bölümler:** BU'AN cüzdan bakiyesi (seviye, seri, lig ve rozetler 10 Ara 2026'dan beri `buan/seviye|seri|lig|rozetler`'de), Pazar, İzle / Adım / Cevapla /
  Davet / Çek Kazan akışları, QR okut (BUAN check-in), hikâyeler, oyunlar. Fırsatlar ve BU'AN görevleri (Kazan listesi,
  Günlük Şans, geçmiş) 3 Ara 2026'dan beri canlıya bağlı, sekmeleri açık (bkz. "Fırsatlar ve BU'AN"). Keşfet'te
  okunamayan ya da boş gelen blok çizilmez. Hikâyeler canlıda yeni fırsat, yaklaşan etkinlik, haber ve duyurudan
  üretilir (`LiveStoryService`; görülenler cihazda). Kartım `kartim/kod` ucuna bağlı (2 Ara 2026'da canlıda açık); uç
  kapalıyken genel hata ekranı ("Tekrar dene"). Harita canlıda tesis koordinatlarından. Karşılığı olmayan yol Keşfet'e
  döner, sekmesi çizilmez (`Routes.isLiveUnavailable`, `app_router` yönlendirmesi). İlgi alanları adımı akıştadır: seçenekler uygulama kataloğundan,
  seçim bellekte bekler ve girişten hemen sonra `PUT profil/ilgi-alanlari` ile hesaba yazılır (cihaza yazılmaz;
  `LiveInterestsService`). Fırsatların "Önerilen" sırası (Keşfet "Sana Özel Fırsatlar") seçilen alanların kategorilerini
  öne alır. Bonus rozetleri, "500 BUAN kap" metni ve profil lig/rozet kartı gizlenir. Profildeki
  ve Keşfet'teki "Anketler" canlıda program memnuniyet anketlerine açılır (mock tasarımda "Cevapla Kazan" quiz'i).
- **Uygulama yapılandırması:** `LiveAppService` — `/app/config` yerine sabit (bakım yok, bonus 0); yasal metinler
  `GET onay-metinleri` içinden türe göre (KVKK, AYDINLATMA, GIZLILIK, KAYIT_SARTLARI, SAGLIK_BEYANI). Tasarımdaki
  "KVKK Aydınlatma Metni" `AYDINLATMA` türünden, "Açık Rıza Metni" `KVKK` türünden (panelde "KVKK açık rıza") okunur.
- **Testler:** `test/core/network/live_client_test.dart`, `test/data/services/live/*_live_test.dart` (fikstürler
  `assets/live_fixtures/**`, DTO kodundan üretilmiş, kişisel veri yok).

## 11 Ara 2026 eki

Web'in kullandığı vatandaş uçlarının 120/122'si bağlandı; uç bazında hangi servis/ekran olduğu `WEB_MOBIL_API_ESLEME.md`'de
(betikle üretildi). Yeni uyarlayıcılar: `LiveContentService` (bannerlar, popuplar, SSS, haberler, kategoriler, diller),
`LiveSearchService` (`arama`, `arama/populer`, `arama/tiklama`; eski programlar+tesisler+fırsatlar birleştirmesi kalktı),
`LiveRatingService` (başkalarının değerlendirmeleri, beğen, bildir), `LiveConsentService` (`profil/onaylar`),
`LiveAccountExtraService` (karne, giriş bağlantıları, Niteliklerim), `LiveCatalogService` (tesis kategorileri, hizmetler,
dersler, eğitmen, takvim), `LiveFirmService` (firma paneli); `LiveNotificationService` (`okunmamis-sayisi`, `tumunu-oku`),
`LiveSurveyService` (genel anketler), `LiveFacility/Cart/ApplicationService` (kayıt durumu, grup uygunluğu, seri, başvuru
önerileri, iptal önizlemesi, fiyat, başvuru düzeltme, kalem formu/onayları), `LiveBuanService` (çocuk ligi, puan hareketleri),
`LiveAuthService` (`scope-reddi`). Aşağıdaki tablolardaki "[yayında değil]" notları `tesisler/yakinimda`, `DELETE rezervasyon`
ve `bildirimlerim/okundu` için geçersiz: bu çağrılar kaldırıldı.

## Eşleme tablosu

Durum: **Eşlendi** = birebir; **Kısmen** = eksik alan/varsayım var; **Yok** = canlı karşılığı yok (mock ya da `live.yok`).

### Kimlik ve profil
| Mobil | Canlı | Durum |
|---|---|---|
| `AuthRepository.signInWithBursaHesap()` | `auth/bursa-hesap/baslat {kayit, mobil: true}` (`mobil_kapali` → `mobil: false`) → tarayıcı → `auth/bursa-hesap/callback {kod, durumToken, cihazTipi, cihazAdi}` | Eşlendi |
| `login/sendOtp/verifyOtp/verifyMernis/register/forgotPassword/parentConsent` | sunucuda 404 (`Kimlik:YalnizMerkeziGiris`) → `NotFoundException(code: kimlik.yalniz_merkezi_giris)` | Yok |
| token yenileme | `POST auth/token-yenile {refreshToken}` → `TokenYaniti` (döndürmeli; anonim uç). Kilitlenme testleri: `test/core/network/token_refresh_test.dart` | Eşlendi |
| `ProfileService.me()` | `GET profil` (VatandasDto) → `UserProfile` (seviye/BUAN/seri varsayılan) | Eşlendi |
| `stats()` | `GET profil.kayitSayisi` → `eventsAttended`; `pendingPayments` ← `kayitlarim` (BEKLEMEDE + ödeme BEKLEMEDE/YOK), `openSurveys` ← `anket/bekleyenler` sayısı; liste alınamazsa o rozet 0. İlçe sırası ← `buan/lig?kapsam=ILCE` `ben.sira` (lige katılmayanda karo gizli), rozet vitrini ← `buan/rozetler` (kazanılanlardan ilk 4, sayı = kazanılan); uç okunamazsa o bölüm çizilmez (`rankLive`, `badgesLive`). Profil başlığındaki seviye çipi `me()` içinde `buan/seviye`'den | Eşlendi |
| `preferences()/updatePreferences()` | `GET/PUT bildirim-tercihlerim` (`TercihGorunumu` → `NotificationPrefs.channels`; Ayarlar'da canlıda "Kampanya ve duyurular" + push/SMS/e-posta/WhatsApp; kanallar yalnız ticari iletiyi etkiler, işlem mesajları her zaman gider; `hatirlatmaSaat` olduğu gibi geri yazılır) + `PUT profil/dil`. Arayüz dili cihazda (`LocaleController`, `pref.locale`) | Eşlendi |
| `children()` / `refreshChildren()` | `GET profil/cocuklar`; eşitleme `POST auth/bursa-hesap/cocuklar/yenile {refreshToken}` (önce `profil/cocuklar` jetonu tazeler). Çocuk İşlemleri'nde aşağı çekince; 422 `merkezi_kimlik.yeniden_giris` → uygulama içi pencerede yeniden giriş (`reconnectBursaHesap`, oturum kapanmaz) | Eşlendi |
| `requestDeletion()` | çevrim içi silme ucu yok (site de Destek'e yönlendiriyor) → KVKK silme talebi destek kaydı (`POST ticket`, "Genel talep", konu `KVKK hesap silme talebi`); makbuz = kayıt numarası, 30 gün. Merkezi Bursa Hesabı'na bağlantı yok (uygulama oraya yalnız giriş ve üyelik için gider) | Eşlendi (talep) |
| telefon ve e-posta değişimi (`LiveContactChangeService`, `ContactChangeRepository`) | Ayarlar › Telefon: `POST auth/bursa-hesap/profil/telefon/degisim {refreshToken, yeniTelefon}` (eski ve yeni numaraya kod) → `…/degisim/tamamla {eskiTalepId, eskiKod, yeniTalepId, yeniKod, totpKodu?}`. E-posta: `POST …/profil/eposta/degisim {refreshToken}` (kimlik doğrulama kodu, SMS ya da e-posta) → `…/degisim/tamamla {dogrulamaTalebiId, kod, yeniEposta, totpKodu?}` → `…/degisim/dogrula {kod}`; iptal `DELETE …/eposta/degisim`. Her gönderimde `Idempotency-Key` (aynı anahtar yalnız ağ hatasından sonra); gövdedeki yenileme jetonu bayatsa (401 `oturum.gecersiz`) bir kez tazelenip yinelenir. Hata kodları alan hatasına, kalan deneme / bekleme süresine ve "yeniden giriş"e çevrilir (`ProblemDetails` ek alanları `AppException.extras`). Satırlar `islemler.profilDuzenleme`'ye göre: açık → form, `yenidenBaglan` → uygulama içi yeniden giriş, `yakinda` → yalın bilgi satırı (değiştirilemez) | Eşlendi |
| ilgi alanları (`InterestsService`) | `GET/PUT profil/ilgi-alanlari` (`{kodlar}`; kod ↔ katalog kimliği `LiveInterestsService.codes`). Kayıttan önceki seçim bellekte, girişte `saveHeld` | Eşlendi |
| `updateContact()`, `verifyContact()`, `changePassword()`, `uploadAvatar()` | tasarımdaki tek adımlı akışın ucu yok → `live.yok` (canlıda telefon / e-posta üstteki akışla değişir). Şifre değişiminin ucu yok: satır çizilmez; biyometrik giriş satırı yok (giriş OIDC); avatar düzenleme yok, ad-soyad baş harfleri gösterilir | Yok |
| `accountOperations()`, `addChild()`, `removeChild()` | `GET auth/bursa-hesap/islemler` → `{durumlar: {cocukEkleme, cocukKaldirma, profilDuzenleme, nitelikBasvurusu}}`, her biri `acik` / `yenidenBaglan` / `yakinda` (okunamazsa hepsi kapalı sayılır). Ekleme `POST auth/bursa-hesap/cocuklar {refreshToken, tcKimlikNo, dogumTarihi, sorumlulukBeyani}` (çocuk Bursa Hesabı'nda açılır, güncel liste döner), kaldırma `DELETE auth/bursa-hesap/cocuklar/{id} {refreshToken}` (409 `cocuk_kaldirma.acik_kayit_var`); ikisi de `Idempotency-Key`. Kart ve satır duruma göre form ya da uygulama içi yeniden giriş; kapalıyken ekleme kartı çizilmez, nitelik ekranında yalnız mevcut başvurular; Bursa Hesabı'na bağlantı yok | Var |
| `discountTypes()/discounts()/createDiscount()` | `GET indirimlerim`, `POST indirim/basvur {indirimId}` (tanım listesi ucu yok) | Kısmen |
| `uploadDiscountDocument()` | `POST dosya/yukle` → imzalı URL'e PUT → `POST dosya/{id}/tamamla` (varlikTipi INDIRIM) | Eşlendi |
| `logout()` | `AuthService.signOutRemote()` → `auth/bursa-hesap/cikis` | Eşlendi |
| `CouponService.wallet()/movements()/redeem()` | `GET bakiyem`, `GET kuponlarim`, `GET bakiye/hareketler`, `POST kupon/ekle {kod}` | Eşlendi |
| `CardService.card()/token()` | `GET profil` (kart yüzü + Kart bilgileri: `id` → kopyalanabilir kullanıcı kimliği, `tcNoMaskeli`, `dogumTarihi`, `olusturmaTarihi`) + `POST kartim/kod` (QR + kısa kod) → uç kapalıyken (404) genel hata ekranı ("Tekrar dene") | Kısmen (uç bekleniyor) |

### Bildirim, destek, anket
| Mobil | Canlı | Durum |
|---|---|---|
| `NotificationService.list()` | `GET bildirimlerim` (kategori süzgeci istemcide; `hedefTipi/hedefId` → `AppLink`: PROGRAM→event, KAYIT/ODEME→applications, TICKET→support, ANKET→anket listesi; hedef alanları **[yayında değil]** → link yok) | Kısmen |
| `readAll()` / `read(id)` | `POST bildirimlerim/okundu {bildirimIdler: []}`; tek bildirim `POST bildirimlerim/{id}/okundu` (satır açılınca). Uç 404 ise (henüz yayında değil) okundu id'leri cihazda (`user.notifications.readIds`). Okundu uçları **[yayında değil]** | Kısmen (bugün yerel) |
| cihaz push token | `POST/DELETE cihazlar/token` **[yayında değil]** → `LiveDeviceService` (FCM/APNs yok → DI'ya bağlı değil) | Hazır (bağlanmadı) |
| `SupportService.tickets()/submit()` | `GET ticket-kategorileri`, `GET ticketlarim`, `POST ticket`, ek → `dosya/yukle` (TICKET) | Eşlendi |
| `SupportService.ticket(id)/reply()` | `GET ticket/{id}` (`VatandasTicketDetayi {ozet, aciklama, mesajlar[{yazarTipi VATANDAS/PERSONEL/SISTEM}]}`), `POST ticket/{id}/mesaj {icerik}`; kapanmış talep 422 `ticket.kapali`. Ekran: Destek › talep satırı → `/profil/destek/{id}` (yazışma + yanıt alanı) | Eşlendi |
| `GamesService.quizQuestions()` (`LiveGamesService`) | `GET icerik/bilgi-yarismasi/sorular?adet=10&dil=tr\|en` (anonim, `no-store`) → düz dizi `[{id, soru, secenekler[4], dogruSecenek, aciklama, kategori, zorluk}]`; yayındaki havuzdan rastgele, İngilizcesi olmayan soru Türkçe döner. Bursa Bilgi Yarışması her oyunda yeni 10 soru ister; hata ya da 10'dan az soru → uygulamadaki 26 soruluk banka. 11 Ara kararıyla uç artık `dogruSecenek`/`aciklama` döndürmüyor (BU'AN Cevapla Kazan cevabı sızmasın): bu alanlar olmadan soru atlanır, oyun uygulamadaki bankayla oynanır (puan BU'AN beyan göreviyle). Uç web reposunda `gk-buan-kazan` dalında, **[yayında değil]** | Eşlendi |
| `faq()` | ayrı uç yok; CMS `SSS` bloğu `{sorular:[{soru, cevap}]}` (`ogeler` / düz dizi de): önce `icerik/sayfa/sss`, yoksa `icerik/anasayfa` blokları (site SSS'yi anasayfa bloğundan gösterir). Blok yoksa bölüm gizli | Eşlendi |
| `SurveyService.pending()/form()/submit()` (`LiveSurveyService`) | `GET anket/bekleyenler` (yalnız şu an yanıtlanabilenler), `GET anket/{gonderimId}`, `POST anket/{gonderimId}/yanit {yanitlar: [{soruId, puan?, metin?}]}`. Tipler: PUAN_1_5 → `puan` 1–5, EVET_HAYIR → `metin` "EVET"/"HAYIR", SECIM → seçeneğin kendisi, ACIK_UCLU → `metin` (sunucu 1000 karakterde keser). Yalnız doldurulan sorular gider (boş alan sunucuda 500 verir); hata 422. Ekran: Profil › Anketler (liste + form, `/profil/anketler/{id}`), Keşfet "Anketler" kısayolu; "N açık" rozeti `stats().openSurveys` (bekleyen sayısı). BU'AN ödülü ve sonuç yüzdeleri yok (site ile aynı) | Eşlendi |

### Hizmetler, satın alma, ödeme, başvurular

Sepet yok (10 Ara 2026): kayıt tek tek alınır, düğme "Satın al". Sunucudaki `rezervasyon` (SepetDto) aynı anda tek kaydı
taşır: `hold()` önce açık kalemleri bırakır, Satın al ekranından ödemeye geçmeden çıkılınca tutulan yer bırakılır
(ödemeye geçildiyse dokunulmaz, süresi dolunca sunucuda boşalır).

| Mobil | Canlı | Durum |
|---|---|---|
| `FacilityService.pools()` | `GET tesisler` (branşı "yüz…" olanlar) | Kısmen |
| `items(facilityId)` | `GET programlar?tesisId=` | Eşlendi |
| `sessions(itemId, from, to)` | `GET programlar/{id}/takvim?tarih=` + `GET programlar/{id}` + `GET profil` + `GET profil/cocuklar` | Eşlendi |
| `programConditions(programId, participantId, child)` | `GET programlar/{id}/sartlar?cocukId=` (`KatilimSartlariDto`: maddeler + durum, beyanlar, `belgeTuru`, `beyanBelgeyeDenk`, `eylem`; `ucretMuafiyeti`; `veliKaydi.ucret`). Hata/404 → başvuru ekranı sabit beyan kutularına döner | Eşlendi |
| `joinWaitlist()` | doğrudan uç yok (bekleme `rezervasyon/onayla {beklemeyeDus:true}`; teklifler `bekleme-teklifleri`) | Yok |
| `sportsCatalog()` | `GET spor-dallari` + `donemler` + `kategoriler` + `programlar?sadeceKayitAcik=true` | Kısmen |
| `tennisProducts()` | `GET programlar?sporDali=tenis` | Kısmen |
| `CartService.cart()/hold()/removeItem()/clear()` | `GET rezervasyon` (`rezervasyonBitis` → expiresAt, alan yoksa son yer-tut yanıtı; sunucu saati yanıtın HTTP `Date` başlığından, başlık yoksa cihaz saati), `POST rezervasyon {programId, cocukId?, grupId?, seansId?, beyanlar?, basvuruYanitlari?, onayKabulleri?}` (`beyanlar` = katılım şartlarında işaretlenen kodlar; şart ucu yoksa sabit sağlık/veli/yüzme beyanı) (`seansId` yalnız `kayitModeli=SEANS` programda, ön denetimde de; diğer modellerde sunucu 400 döner), `DELETE rezervasyon/kalem/{id}` (404 = zaten bırakılmış: sunucu eşlik grubunu birlikte siler), clear = `DELETE rezervasyon` (404/405 → kalem kalem). Süre dolunca uygulama yeri silmez; ödeme sürerken de dokunmaz ve Satın al ekranından geri çıkılamaz (onay yarıda kalmasın). Yeri sunucunun dakikalık temizliği bırakır. `rezervasyonBitis`/`sunucuZamani`/`DELETE rezervasyon` **[yayında değil]** | Kısmen |
| `checkout()` | `POST rezervasyon/onayla {beklemeyeDus, bakiyeKullan}` + `Idempotency-Key` → ödeme gerekiyorsa `GET odeme/taksit-secenekleri?kayitId=` (hizmet bedeli; 0 ise kartsız `POST odeme/baslat`, kayıt onaylanır). Onay geçtikten sonra ödeme hazırlığı düşerse kayıt oluşmuş sayılır: "Kaydın oluşturuldu ama ödeme başlatılamadı" yazar, Başvurularım açılır (site gibi); veli eşliğinde ödemesi kalan öteki kayıt da hatırlatılır | Eşlendi (discountId yok) |
| `PaymentLauncher.pay()` | kart ekranı → `POST odeme/baslat {kayitId, redirectUri, kart, taksitSayisi: 1}` → `FORM`/`HTML`: sitenin `/odeme/3d/{denemeNo}` ara sayfası (POST `anahtar`) uygulama içi web görünümünde, `YONLENDIR`: `redirectUrl`; site `/odeme?deneme=` adresine dönünce `GET odeme/{id}/durum` (6 deneme, 1–5 sn) | Eşlendi |
| `ApplicationService.list()/cancel()/ticket()` | `GET kayitlarim`, `POST kayitlarim/{id}/iptal`, `POST kayitlarim/{id}/qr` | Eşlendi |

### İçerik, etkinlik, yer, arama
| Mobil | Canlı | Durum |
|---|---|---|
| `HomeService.home()` | yalnız canlı: `icerik/anasayfa` (yoksa `icerik/duyurular`; öğe `baglanti`'sı uygulama ekranına ya da sitedeki sayfaya; `SLIDER` slaytları `icerik.slaytlar` → banner: etiket `sekme`, CTA ilk açılabilir buton, üyelik butonu yalnız misafirde, ton sahneden; aktif kurs öğesi "Kayıt açık · Yerini ayırt") + `programlar?tip=ETKINLIK` (sitedeki vitrin gibi kayıt durumuna bakılmaz; `kategoriTipi` süzgeci, bitiş günü geçmiş elenir) + `tesisler` (izinli konum varsa en yakın koordinatlı tesis + mesafe) + tasarımdaki 8 kısayol (Gençlik Merkezleri → adı eşleşen tesis); ad oturumdan, okunmamış sayısı `bildirimlerim`'den. "Bugünün Görevleri" ← `buan/gorevler` (yapılabilir olanlar, günlük önce, en çok 4), "Sana Özel Fırsatlar" ← `firsatlar?siralama=ONERILEN` (en çok 6; bitişsiz fırsatta "Süresiz"); boş gelen blok çizilmez. Hikâyeler yeni fırsat, yaklaşan etkinlik, haber ve duyurudan üretilir (`LiveStoryService`); puan, seri ve lig okunamazsa çizilmez; içerik yoksa "burası sakin" kartı | Eşlendi |
| `EventService.feed()` | `GET kategoriler` (tip ETKINLIK) + `GET programlar?tip=ETKINLIK[&kategoriId]` (tarih süzgeci istemcide; kategori kimliği `kategoriId`, yoksa ad eşlemesi; `kategoriTipi != ETKINLIK` elenir; `kategoriId/kategoriTipi` **[yayında değil]** → bugün ad eşlemesi) | Eşlendi |
| `detail(id)` | `GET programlar/{id}` (`basvuruDurumu` → applicationStatus: SEPETTE/BEKLEMEDE/ONAYLANDI→applied, BEKLEME_LISTESI→waitlisted, YOK/IPTAL→none — **[yayında değil]**, bugün hep none; `tesisSlug` → placeId (yayında); katılımcı/kota/kapak varsayılan) | Kısmen |
| `CartService.verifyCoupon()` / `checkout(couponCode)` | `POST kupon/dogrula {kod, tutar, programId, cocukId?}` → `{gecerli, indirimTutari, mesaj}` (önizleme, kupon harcanmaz; sunucu kategori/kurum kapsamını `programId`'den çözer). Önizleme, sunucunun kuponu uyguladığı kalemle yapılır: `tutar` o kalemin fiyatı; veli eşliğinde sunucu kodu yalnız velinin kalemine uygular (`cocukId` gitmez), velinin kalemi ücretsizse kodu uyarısız düşürür, bu yüzden kupon satırı gösterilmez. Site `tutar`'a ek dönemleri ve veli ücretini de katar. Onaylamada `kuponKodu`. Sunucu kuponu tam fiyata tek kaleme, sonra bakiyeyi uygular; geçersiz kupon kaydı engellemez. Ekran: Satın al'da "Kupon kodu" satırı + kod sayfası | Eşlendi |
| `ApplicationService.offers()/respondOffer()` | `GET bekleme-teklifleri` (`BeklemeTeklifiDto`, `sonYanitZamani`), `POST bekleme-teklifleri/{id}/kabul\|red` (204); süresi geçen 422 `teklif.yanitlanamaz`. Ekran: Başvurularım › Aktif başında "Yer açıldı" kartları | Eşlendi |
| `ProfileService.documents()/uploadDocument()` | `GET dosya/belgelerim` (`BelgeOzeti`), `dosya/yukle {varlikTipi VATANDAS\|COCUK, cocukId?, belgeTipi?}` → PUT → `tamamla`. Belge kişiye bağlanır; türü ve sahibi eşleşen, taranmış (AKTIF) belge kriterde sayılır. Ekran: Profil › Belgelerim; başvuruda 422 `sepet.uygunsuz` → "Belgelerim'e git" | Eşlendi |
| `apply(id)` | `GET rezervasyon` → açık her kalem için `DELETE rezervasyon/kalem/{id}` (404 = zaten bırakılmış; önceki denemeden kalan kalem de burada gider, bkz. D9) → `GET profil` → `POST rezervasyon {programId, cocukId?, grupId?, seansId?, beyanlar?, basvuruYanitlari?, onayKabulleri?}` → `POST rezervasyon/onayla {beklemeyeDus, bakiyeKullan: false}`. Sonuç: TAMAMLANDI → applied; `odemeBekliyor` + `kayitId` → paymentPending (ödeme hemen başlar, veli eşliğinde velinin kaydı da sırayla); KONTENJAN_DOLDU + `beklemeSirasi` → waitlisted; başka durum hata (`rezervasyon.<durum>`). Onay kesin reddedilirse (4xx) tutulan kalem silinir; sonuç belirsizse (zaman aşımı, 5xx) silinmez, onay sunucuda sürüyor olabilir. Her deneme yeni Idempotency-Key gönderir (site gibi): anahtar yeniden kullanılsaydı yarıda kesilen onayın kaydı 409 `idempotency.isleniyor` verirdi, o da kesin ret sayılır. Mükerrer kaydı tutmadaki program denetimi önler (`kayit.mevcut`, `kayit.odeme_bekliyor`, `kayit.bekleme_listesinde`) | Kısmen (bakiye/kupon yok) |
| `PlaceService.toggleFavorite()` | `GET favorilerim?hedefTipi=TESIS` (detayda, yalnız girişliyken) + `POST favori {hedefTipi: TESIS, hedefId: guid}` → `{basarili, favoride}`; slug → GUID detay yanıtından | Eşlendi |
| `PlaceService.detail()/nearby()` | `GET tesisler/{slug}`, `GET tesisler/yakinimda?enlem&boylam&yaricapKm=25` (`uzaklikMetre`) **[yayında değil]**; 404 → `GET tesisler` + istemci haversine | Kısmen (bugün haversine) |
| `PlaceDetail.contacts` (tesis detayı "İletişim") | `TesisDetayDto.iletisim [{tur, etiket, deger}]` (panel sırası; tür TELEFON/CEP/FAKS/EPOSTA/WEB/WHATSAPP/DIGER). Bağlantı sitedeki kuralla (`panel/shared/iletisim`): telefon/cep → `tel:`, e-posta → `mailto:`, web → yalnız https, WhatsApp → `wa.me/90…`; faks ve diğer düz metin. Etiket yoksa tür adı yazılır; liste boşsa bölüm çizilmez | Eşlendi |
| `SearchService.search()` | `programlar?arama=` (tip süzgeci yok; `kategoriTipi` ETKINLIK → etkinlik, diğerleri — kurs, havuz seansı, kiralama — "Kurs ve hizmetler" sekmesi, dokununca seans ekranı) + `tesisler?arama=` + `GET firsatlar?sayfa=1&boyut=20` (sunucuda arama parametresi yok: başlık / iş ortağı / indirim metni istemcide süzülür; hata → fırsat sonucu boş) | Kısmen |
| etkinlik paylaşımı | `https://genclik.bursa.bel.tr/etkinlikler` (sitede etkinlik detay sayfası yok; metin etkinlik adını taşır) | Kısmen |
| `MapService.pins()` (`LiveMapService`) | "Yerler" katmanı `tesisler`'in koordinatlı kayıtlarından; ikon, pin rengi ve çipler tesis kategorilerinden (`kategoriler[].slug`: genclik → gençlik ikonu, spor, tiyatro, sosyal, kultur, galeri; bilinmeyen kategori sunucu adıyla çip, düz iğne; çok kategorili tesis her çipte). "Etkinlikler": bitmemiş `programlar?tip=ETKINLIK`, tesisinin (`tesisSlug`) koordinatına iğnelenir (aynı tesistekiler aralıklı), kategoriler etkinlik kategorilerinden. "Fırsatlar": `firsatlar?boyut=50` + her biri için `firsatlar/{id}` → koordinatlı şube (`subeler[].enlem/boylam`) başına iğne, çipler fırsat kategorilerinden; sonuç 5 dk bellekte. Liste uçunda koordinat yok (N+1 istek); şubesi koordinatsız fırsat haritada yok | Eşlendi |
| tesis "Burada yapabileceklerin" | `programlar?tesisId={guid}&tip=ETKINLIK` → yaklaşan etkinlikler (en çok 5); "Check-in yap" QR Okut'u açar (`tesis-girisi`); görev (BUAN) yok | Kısmen |
| `popular()` | uç yok → aktif spor dalları (`spor-dallari`, en çok 10); sunucu araması addaki metni bulur | Kısmen |
| `StoryService` | yok → mock | Yok |

### Fırsatlar ve BU'AN (3 Ara 2026; web sitesiyle aynı uçlar)
| Mobil | Canlı | Durum |
|---|---|---|
| `OpportunityService.list()` (`LiveOpportunityService`) | `GET firsatlar?kategori=&siralama=&enlem=&boylam=&sayfa=&boyut=` (sayfalı `FirsatOzeti`). Süzgeçler: Yeni → YENI, Bitiyor → BITIS, Yakınımda → YAKIN (konum izni istenir; konumsuz 422 `firsat.konum_gerekli`), Favoriler ve hepsi → ONERILEN. Konum yalnız mesafe için gider, saklanmaz, önbellek anahtarına girmez. Stok boş = sınırsız; bitiş yok = "Süresiz"; iş ortağı logosu `medya/{id}/icerik` | Eşlendi |
| `categories()` | `GET firsatlar/kategoriler` → `[{kategori, firsatSayisi}]`; fırsatı olmayan gizli, en çok fırsatı olan önce; ad ve ikon uygulamada (11 kategori, TR/EN) | Eşlendi |
| `detail(id)` | `GET firsatlar/{id}?enlem&boylam` (konum yalnız izin önceden verilmişse) → açıklama, iş ortağı tanıtımı, şubeler (en yakın önce, adres), nasıl kullanılır, koşullar, son gün, kod geçerlilik saati, kişi başı sınır; oturumla `uygunluk` (uygun değilse sunucu mesajı) ve `aktifTalepId` | Eşlendi |
| `claim(id)` | `POST firsatlar/{id}/talep` (`Idempotency-Key`) → KASADA_QR: QR içeriği + 6 haneli yedek kod; KISIYE_OZEL_KOD / ORTAK_KOD: kod (`kodQrGosterilir` ise kodun QR'ı da); `sonKullanmaAni` varsa geri sayım. 422 `stok_bitti`, `limit_doldu`, `yas_uygun_degil`, `sure_disi` → sunucu mesajı | Eşlendi |
| `mine()` | `GET firsatlarim?sayfa=1&boyut=100` → AKTIF / KULLANILDI / SURESI_DOLDU; kod yalnız aktif talepte | Eşlendi |
| `setFavorite()` | uç yok → cihazda (`opportunities.favorites`) | Cihazda |
| Fırsat puanlama / "Fırsat Kullan Kazan" | analiz kararıyla kaldırıldı: fırsat kullanımına ya da puanlamaya BU'AN verilmez (site ve mobil) | Kaldırıldı |
| `BuanService.tasks()` (`LiveBuanService`) | `GET buan/gorevler` (oturumla kişi durumu dolar) → Günlük / Haftalık / Tek Seferlik / Özel Kampanyalar. `kisiDurumu`: YAPILABILIR → yapılabilir, ONAY_BEKLIYOR → bekliyor, UYGUN_DEGIL → yaş kilidi, TAMAMLANDI + `sonrakiZaman` → o ana dek sıklık kilidi, TAMAMLANDI → bitti; `siklikTuru/Degeri` → "Haftada 2"; `donemdeTamamlanan/donemHakki` → ilerleme; `AYDA_N` → "Ayda N". Otomatik türler (`otomatik`: ANKET → survey, TESIS_GELIS → qr, ETKINLIK_KATILIM → attend, DAVET → invite, ADIM → steps + `adimEsigi`, UYGULAMA_GIRIS → appLogin) kartta "Otomatik" ve nasıl kazanıldığı, detayda "Yaptım" yok (anket görevinde "Anketlere git"); `gorselUrl` (göreli → API kökü) kart karosu ve detay görseli; `gunlukTavan/haftalikTavan/aylikTavan` → "Sınır: günde en çok N …". Yaş ve sözleşme denetimi sunucuda (Bursa Hesabı) | Eşlendi |
| Uygulamada tamamlanabilen görevler (`BuanMappers.listable`; Keşfet "Bugünün Görevleri" ve Kazan listesi) | `GET buan/mobil-durumu` `etkin` + `buan/gorevler`: `ADIM` (eşiği varsa) ve `UYGULAMA_GIRIS` görevleri yalnız mobil BU'AN açıkken listelenir; adım kartı adım ekranına açılır (Sağlık verisi → `POST buan/adim`). Başlığı adım / uygulama girişi / anket olan `BEYAN` görevi listelenmez (izlenen iş "Yaptım, bildir" ile beyan edilmez; kurum görevi kendi türüyle açmalı). Keşfet'te görev yoksa blok çizilmez (9 Ara 2026) | Eşlendi |
| `completeTask()` | `POST buan/gorevler/{kod}/tamamla {metin?}` → `GorevTamamlamaSonucu`. BEYAN görevi detayda "Yaptım, bildir" (`metinGerekir` ise 10–1000 karakter açıklama; https `baglanti` → "Bağlantıyı aç"). YAZILDI / YAZILACAK → bitti + "+N BU'AN kazandın"; ONAY_BEKLIYOR → panel onayı bekler. 422 `beyan_metni_gerekli`, `donem_hakki_doldu`, `onay_bekliyor`, `yas_uygun_degil`, `merkez_hesabi_yok`, `merkez_reddetti`, `puan_kapali` → sunucu mesajı | Eşlendi |
| `transactions()` | `GET buan/gorevlerim?sayfa&boyut=20` → geçmiş, sayfa imleci; satırda durum (Onay bekliyor / Yükleniyor / Reddedildi + gerekçe / Yüklenemedi). Bu sistemde harcama yok → canlıda Harcama süzgeci gizli. Geçmiş oturum ister | Eşlendi |
| `points()` | `GET puanlarim?sayfa&boyut=20` → Profil › Puanlarım: `kazanilanToplam` (kişinin kendi yazılmış puanı), `bekleyenToplam`, satırlar BU'AN görevi ya da "Program tamamlama", `cocukId` dolu satır "Çocuğunun hesabına"; sonraki sayfa `sayfa × boyut < toplamKayit`. Uygulama içi cüzdan: BU'AN ekranındaki "Cüzdanı aç" buraya gelir (siteye gitmez). Bakiye Bursa Hesabı'nda: hediye pazarı açıkken (`hediye-pazari` etkin) `GET hediye-bakiyem` → `harcanabilir` özette "Bakiyen"; kapalıysa ya da okunamazsa "Toplam bakiyen Bursa Hesabı cüzdanında." notu | Eşlendi |
| `BuanTasksService.spinStatus()/spin()` (`LiveBuanTasksService`) | `buan/gorevler` içindeki SANS görevi: dilimler `sansDilimleri`; çevirme `POST buan/gorevler/{kod}/tamamla` (dilim ve tutar sunucuda seçilir, `dilimSirasi` 0 tabanlı) | Eşlendi |
| İzle Kazan: `currentVideo()/videoHeartbeat()/completeVideo()` | `VIDEO_IZLE` görevi: `POST buan/gorevler/{kod}/izleme` → izleme token'ı, `enErkenTamamlamaAni`, `sonGecerlilikAni`; `POST …/izleme/tamamla {izlemeToken}`. Oturum yerelde göreli ömürle tutulur (cihaz saati kaysa da), `izleme_gecersiz`/`izleme_suresi_doldu` → bir kez yeni oturum; `izleme_erken` → kalan süre sonra bir kez daha. Yaş kilidi ileri sarmayı engellemez | Eşlendi (11 Ara) |
| Cevapla Kazan: `activeQuiz()/answer()/completeQuiz()` | `BILGI_YARISMASI` görevi: `POST buan/gorevler/{kod}/yarisma` → `{yarismaToken, sorular[], azamiCevapSaniye, okumaPayiSaniye, …}` (soruların hepsi başta, doğru şık gelmez); `POST …/yarisma/cevap {yarismaToken, soruId, secenek 0–3\|null, sureMs}` → `{dogru, dogruSecenek, aciklama?, sureAsildi}`; `POST …/yarisma/tamamla` → `GorevTamamlamaSonucu`. Cevap başarısızsa şık kilitli kalır; 409 bir kez yeniden gönderilir; `yarisma_gecersiz`/`yarisma_suresi_doldu` → "Yeniden başlat". Görev `?gorev=kod` ile açılır, bilinmeyen kod varsayılana düşer. **[yayında değil]** (`gk-buan-kazan`) | Eşlendi (11 Ara) |
| Çek Kazan / Fikrin ile Kazan: `reportTypes()/myReports()/submitReport()` | `FOTOGRAF` / `FIKIR` görevi (`turVerisi`: konular, tema). Fotoğraf önce `BUAN_FOTOGRAF` belgesi: `dosya/yukle` → PUT → `dosya/{id}/tamamla` (jpeg/png/webp, sunucu yeniden kodlar ve EXIF'i siler; 409 `dosya.tamamlama_suruyor` ve 503 `dosya.mesgul` → aynı belgeyle bir kez yeniden dene); sonra `POST buan/gorevler/{kod}/tamamla {metin, konu, belgeId?, konum?}` → panel onayı. Konum yalnız kullanıcı açarsa gider. Gönderilerim `GET buan/gorevlerim?tur=FOTOGRAF\|FIKIR`. **[yayında değil]** (`gk-buan-kazan`) | Eşlendi (11 Ara) |
| Anket Kazan (`SurveyService.submit()`) | `POST anket/{gonderimId}/yanit` ve `anketler/genel/{sablonId}/yanit` cevabındaki `buanKazanim {tutar, durum}` → "+N BU'AN" rozeti ve bildirim; aynı şablona bağlı ANKET kuralı varsa yalnız o öder (en özgül kural). Alan yoksa rozet çizilmez | Eşlendi (11 Ara) |
| `streak()` | `GET buan/seri` (oturumlu; web ve uygulama girişine ortak) → `BuanStreak`: `gun` → gün sayısı (bugün girilmediyse dünle biten seri), `hafta[] {tarih, girildi, bugun}` → yedi nokta (pazartesi–pazar), `bonusGunu`/`bonusPuani` (0 ya da null → bonus yok). BU'AN üst kartındaki seri satırı ve Keşfet başlığındaki seri çipi (`HomeFeed.streak`) buradan; okunamazsa ya da uç 404 → satır ve çip çizilmez. Gün, site `buan/gunluk-giris` ya da uygulama `buan/uygulama-girisi` ile yazılır | Eşlendi |
| `level()` | `GET buan/seviye` → `BuanLevel`: `seviye`, `ad`, `sonrakiAd`, `sonrakineKalan`, `ilerleme` (0–1, bütün yol), `seviyeler[].ad` → çubuğun altındaki adlar. BU'AN üst kartındaki seviye pill'i ve profil başlığındaki seviye çipi. Seviye bu sitede kazanılan puanın yerel toplamıdır (görev + seri + program tamamlama) | Eşlendi |
| `badges()` | `GET buan/rozetler` → `BuanBadge`: `ad`, `aciklama`, `ikon` (sitenin ikon kataloğu → uygulama ikonu, karşılığı yoksa yıldız), `kazanildi`, `kazanmaAni`; kilitli rozetin koşul metni ekranda `kosulTuru` + `kosulKazanimTuru` + `mevcut/hedef`'ten kurulur ("7 / 10 farklı merkez"; site metinleriyle aynı) | Eşlendi |
| `leaderboard()/joinLeague()/leaveLeague()` | `GET buan/lig?kapsam=GENEL\|ILCE\|ARKADAS` → `BuanLeague` (kademe, üst/alt kademe, yükselme/düşme sayısı, `haftaSonu` → sezon sayacı, `siralama` ilk 50, `ben`, `yukselmeyeKalan`, `ilceler`); bölgeler satırların `bolge` alanından (`serverZones`). İlçe sıralaması kişinin kendi ilçesidir (gezilmez). Katılım açık rızayla: `KATILMIYOR` → üstte "Lige katıl" kartı (ilçe + "Ad S." onayı → `POST buan/lig/katilim {onay: true, ilceKodu}`) ve başlangıç kademesinin önizlemesi, kapsam sekmeleri gizli; `VELI_ONAYI_GEREKLI` / `UYGUN_DEGIL` → bilgi kartı; katılana listenin altında "Lig katılımın" (ilçe ayda bir, `ilceDegisebilirAni`; "Ligden ayrıl" → `DELETE buan/lig/katilim`); `etkin: false` → "Lig şu anda kapalı". Keşfet lig kartı `kapsam=GENEL`'den, yalnız katılana. Veli için çocuk ligi (`buan/lig/cocuklar*`) bağlı değil | Eşlendi |
| `wallet()`, Pazar | uç yok: puan hesap.bursa.bel.tr cüzdanına yazılır → BU'AN ekranında bakiye yerine "Bursa Hesabı cüzdanı" notu ve uygulama içi Puanlarım'ı açan "Cüzdanı aç" (Puanlarım'da okunan bakiye paylaşıldığı için sonra üst kartta da görünür); Pazar `hediye-pazari` açıkken canlı | Yok |
| İzle / Adım / Cevapla / Davet / Çek Kazan | uç yok → rotalar canlıda kapalı (`Routes.buanLiveUnavailable`) | Yok |

## Varsayımlar (`TODO(varsayım)` kodda)

Havuz = branşı "yüz" içeren tesis; yaş kuralları ve yüzme beyanı (`YUZME_BILEN`) sabit; rezerv süresi 5 dk, bitiş
`SepetDto.rezervasyonBitis` (eski sunucuda son yer-tut yanıtı); ödeme dönüş adresi `ApiConfig.paymentReturnUrl`
(`/odeme/donus`, sitenin rotası); tenis = `sporDali=tenis`; etkinlik kategorisi `kategoriId` (eski sunucuda ada göre); yer id = slug;
yakınımda yarıçapı 25 km; bildirim kategorisi `olayKodu`'ndan sezgisel; destek türü
kategori adından; indirim belgesi `varlikId=hakId` ile bağlanır; profil sayaçları `kayitSayisi` + listelerden türetilir;
çocuk listesi girişte ve Çocuklarım'dan (`cocuklar/yenile`) merkezle eşitlenir; hesap silme destek kaydıyla istenir.

## Backend ekibine talepler (öncelik sırasıyla)

1. **Mobil giriş kanalı (BU'AN için):** `HESAP_MOBIL_GIRIS_ENABLED=true` + hesap client'ında `/uygulama/giris-donus`
   `redirect_uri`'si. assetlinks / AASA gerekmez (dönüş uygulama penceresinde yakalanır, 8 Ara 2026).
2. **Test ortamına demo veri:** tesis, program (ETKINLIK dahil), dönem, duyuru; şu an listeler 0 kayıt.
3. Cihaz token ucu (`cihazlar/token`), bildirim okundu ucu (`bildirimlerim/okundu`, `bildirimlerim/{id}/okundu`),
   bildirimde hedef (`hedefTipi/hedefId`), SSS ucu. **Mobil hazır** (404 → yerel işaretleme); backend'de yok.
4. `SepetDto`'ya `rezervasyonBitis` + `sunucuZamani` (sunucu saati şimdilik HTTP `Date` başlığından); `DELETE rezervasyon`. (Yer-tut ve ön denetimde `seansId` backend'de
   yayında; mobil SEANS modelinde gönderiyor.) **Mobil hazır**
   (404/405 → kalem kalem); backend'de yerel çalışma kopyasında var, GitHub'a gönderilmedi.
5. `ProgramOzetDto`'ya `kategoriId/kategoriTipi`, `sporDaliSlug`; `KayitDto`'ya iade tutarı; medya URL sözleşmesi
   (`/depo/`). **Mobil hazır** (alan yoksa ad eşlemesi). `ProgramDetayDto.tesisSlug` yayında.
6. Vatandaşa açık indirim tanımı listesi; profil sayaçları; `tesisler` için çalışma saati; `tesisler/yakinimda`.
   **Yakınımda için mobil hazır** (404 → haversine); backend'de sorgu yazılmış ama controller yolu yok.
7. Program bazlı başvuru durumu (`programlar/{id}` içinde `basvuruDurumu`) ve birleşik arama ucu. **Başvuru durumu için
   mobil hazır** (alan yoksa none); backend'de yerel çalışma kopyasında var, GitHub'a gönderilmedi.
8. BU'AN cüzdanı (bakiye, hareketler) için hesap.bursa.bel.tr puan API'sine mobil erişim ya da Gençlik Kulübü vekil ucu;
   Pazar ve İzle / Cevapla / Çek Kazan uçları (Lig, Rozetler, seviye ve seri 10 Ara 2026'da bağlandı); fırsat favorisi, `FirsatOzeti`'nde şube
   koordinatı (harita katmanı), fırsat araması; BU'AN ve fırsat bildirimleri; hikâye ve fotoğraf raporu modülleri.
   (Fırsatlar ve BU'AN görevleri 3 Ara 2026'da bağlandı.)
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
uçtan uca giriş (madde 1) ve demo veri (madde 2) gelmeden cihazda denenemedi; herkese açık uçlar
(`kategoriler`, `spor-dallari`, `diller`, `takvim`, `icerik/anasayfa`, boş `programlar`/`tesisler`) curl ile doğrulandı.
