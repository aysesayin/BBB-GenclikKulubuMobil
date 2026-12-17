# Canlı API Eşlemesi — genclik.bursa.bel.tr ↔ Mobil Uygulama

Uygulama varsayılan olarak (`BACKEND=live`) belediyenin gerçek sistemine bağlanır; mock yalnız `BACKEND=mock` ile açılır. Bu belge hangi mobil çağrının hangi
canlı uca nasıl gittiğini (gövde, hata kodu, yeniden deneme) tutar. Uç envanteri `WEB_MOBIL_API_ESLEME.md`'de, backend'den
istenenler `BACKEND_EKIBI_TALEPLER.md`'de.

## Mimari

- **Çekirdek:** `ApiConfig.backend` (mock | live), `ApiConfig.liveBaseUrl`, `LiveEndpoints` (tüm canlı yollar,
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
  `POST auth/bursa-hesap/callback` → `TokenYaniti` → `GET profil`. Çıkış: `POST auth/bursa-hesap/cikis`; dönen `cikisAdresi` açılmaz, merkezin oturumu pencere çereziyle silinir.
  Giriş/kayıt ekranları canlıda `BursaHesapPanel` / `LiveRegisterView` gösterir; TC/OTP/MERNİS adımları gizlidir.
- **Uyarlayıcılar:** `lib/data/services/live/live_<alan>_service.dart` mevcut servis sınıfını genişletir, canlı DTO'yu
  `mappers/` ile mevcut freezed modele çevirir.
- **Bağlama:** `lib/core/di/modules/*` içinde `LiveFeatures.on(LiveDomain.x) ? LiveXService(sl<DioClient>(instanceName: liveInstance)) : XService(sl())`.
- **Mock yok:** Canlı modda `MockInterceptor` hiçbir mock dosyası sunmaz; karşılığı olmayan her istek
  `UnavailableException` (`live.yok`) döner; ekran bölümü çizmez ya da geri döner (`LeaveWhenUnavailable`), tam sayfada
  `ErrorStateView` genel hata metniyle "Tekrar dene" gösterir. Uygulamada "Yakında" yazmaz (karar 11 Ara, uygulandı 14 Ara 2026, `e514b3c`).
- **Karşılığı olmayan bölümler:** yalnız BU'AN cüzdan ucu (puan Bursa Hesabı'nda; üst kartta pazar açıkken
  `hediye-bakiyem` harcanabilir puanı, kapalıyken `puanlarim` toplamı) ve hediye pazarı kapalıyken Pazar / Hediyelerim
  (yolları Keşfet'e döner; `Routes.buanLiveUnavailable`, `app_router` yönlendirmesi). BU'AN görevleri (İzle, Adım,
  Cevapla, Davet, Çek / Fikrin ile Kazan, Günlük Şans), merkeze geliş QR'ı (`tesis-girisi`) ve Kartım (`kartim/kod`;
  uç kapalıyken genel hata, "Tekrar dene") canlı uca bağlı. Hikâyeler yeni fırsat, yaklaşan etkinlik, haber ve
  duyurudan üretilir (`LiveStoryService`; görülenler cihazda). Oyunlar cihazda (`LiveGamesService`). Harita tesis
  koordinatlarından. Keşfet'te okunamayan ya da boş gelen blok çizilmez. İlgi alanları adımı akıştadır: seçenekler uygulama kataloğundan,
  seçim bellekte bekler ve girişten hemen sonra `PUT profil/ilgi-alanlari` ile hesaba yazılır (cihaza yazılmaz;
  `LiveInterestsService`). Fırsatların "Önerilen" sırası (Keşfet "Sana Özel Fırsatlar") seçilen alanların kategorilerini
  öne alır. Bonus rozetleri ve "500 BUAN kap" metni gizlenir (bonus 0). Profildeki ve Keşfet'teki "Anketler"
  program ve genel anketlere açılır.
- **Uygulama yapılandırması:** `LiveAppService` — canlı API'de `/app/config` yok: en düşük sürüm, bakım ve mağaza
  adresleri sitenin kökündeki `mobil/surum.json`'dan (`ApiConfig.mobileVersionUrl`; yoksa ya da okunamazsa açılış
  engellenmez); bonus 0; yasal metinler
  `GET onay-metinleri` içinden türe göre (KVKK, AYDINLATMA, GIZLILIK, KAYIT_SARTLARI, SAGLIK_BEYANI). Tasarımdaki
  "KVKK Aydınlatma Metni" `AYDINLATMA` türünden, "Açık Rıza Metni" `KVKK` türünden (panelde "KVKK açık rıza") okunur.
- **Testler:** `test/core/network/live_client_test.dart`, `test/data/services/live/*_live_test.dart` (fikstürler
  `assets/live_fixtures/**`, DTO kodundan üretilmiş, kişisel veri yok).

## Eşleme tablosu

Durum: **Eşlendi** = birebir; **Kısmen** = eksik alan/varsayım var; **Yok** = canlı karşılığı yok (mock ya da `live.yok`).

### Kimlik ve profil
| Mobil | Canlı | Durum |
|---|---|---|
| `AuthRepository.signInWithBursaHesap()` | `auth/bursa-hesap/baslat {kayit, mobil: true}` (`mobil_kapali` → `mobil: false`) → tarayıcı → `auth/bursa-hesap/callback {kod, durumToken, cihazTipi, cihazAdi}` | Eşlendi |
| `login/sendOtp/verifyOtp/verifyMernis/register/forgotPassword/parentConsent` | sunucuda 404 (`Kimlik:YalnizMerkeziGiris`) → `NotFoundException(code: kimlik.yalniz_merkezi_giris)` | Yok |
| token yenileme | `POST auth/token-yenile {refreshToken}` → `TokenYaniti` (döndürmeli; anonim uç). Kilitlenme testleri: `test/core/network/token_refresh_test.dart` | Eşlendi |
| `ProfileService.me()` | `GET profil` (VatandasDto) → `UserProfile` (seviye/BUAN/seri varsayılan) | Eşlendi |
| `stats()` | `GET profil.kayitSayisi` → `eventsAttended`; `pendingPayments` ← `kayitlarim` (BEKLEMEDE + ödeme BEKLEMEDE/YOK), `openSurveys` ← `anket/bekleyenler` + yanıtlanmamış `anketler/genel`, kazanılan ← `puanlarim`, kullanılan fırsat ← `firsatlarim?durum=KULLANILDI`; liste alınamazsa o rozet 0. İlçe sırası ← `buan/lig?kapsam=ILCE` `ben.sira` (lige katılmayanda karo gizli), rozet vitrini ← `buan/rozetler` (kazanılanlardan ilk 4, sayı = kazanılan); uç okunamazsa o bölüm çizilmez (`rankLive`, `badgesLive`). Profil başlığındaki seviye çipi `me()` içinde `buan/seviye`'den | Eşlendi |
| `preferences()/updatePreferences()` | `GET/PUT bildirim-tercihlerim` (`TercihGorunumu` → `NotificationPrefs.channels`; Ayarlar'da canlıda "Kampanya ve duyurular" + push/SMS/e-posta/WhatsApp; kanallar yalnız ticari iletiyi etkiler, işlem mesajları her zaman gider; `hatirlatmaSaat` olduğu gibi geri yazılır) + `PUT profil/dil`. Arayüz dili cihazda (`LocaleController`, `pref.locale`) | Eşlendi |
| `children()` / `refreshChildren()` | `GET profil/cocuklar`; eşitleme `POST auth/bursa-hesap/cocuklar/yenile {refreshToken}` (önce `profil/cocuklar` jetonu tazeler). Çocuk İşlemleri'nde aşağı çekince; 422 `merkezi_kimlik.yeniden_giris` → uygulama içi pencerede yeniden giriş (`reconnectBursaHesap`, oturum kapanmaz) | Eşlendi |
| `requestDeletion()` | çevrim içi silme ucu yok (site de Destek'e yönlendiriyor) → KVKK silme talebi destek kaydı (`POST ticket`, "Genel talep", konu `KVKK hesap silme talebi`); makbuz = kayıt numarası, 30 gün. Merkezi Bursa Hesabı'na bağlantı yok (uygulama oraya yalnız giriş ve üyelik için gider) | Eşlendi (talep) |
| telefon ve e-posta değişimi (`LiveContactChangeService`, `ContactChangeRepository`) | Ayarlar › Telefon: `POST auth/bursa-hesap/profil/telefon/degisim {refreshToken, yeniTelefon}` (eski ve yeni numaraya kod) → `…/degisim/tamamla {eskiTalepId, eskiKod, yeniTalepId, yeniKod, totpKodu?}`. E-posta: `POST …/profil/eposta/degisim {refreshToken}` (kimlik doğrulama kodu, SMS ya da e-posta) → `…/degisim/tamamla {dogrulamaTalebiId, kod, yeniEposta, totpKodu?}` → `…/degisim/dogrula {kod}`; iptal `DELETE …/eposta/degisim`. Her gönderimde `Idempotency-Key` (aynı anahtar yalnız ağ hatasından sonra); gövdedeki yenileme jetonu bayatsa (401 `oturum.gecersiz`) bir kez tazelenip yinelenir. Hata kodları alan hatasına, kalan deneme / bekleme süresine ve "yeniden giriş"e çevrilir (`ProblemDetails` ek alanları `AppException.extras`). Satırlar `islemler.profilDuzenleme`'ye göre: açık → form, `yenidenBaglan` → uygulama içi yeniden giriş, `yakinda` → yalın bilgi satırı (değiştirilemez) | Eşlendi |
| ilgi alanları (`InterestsService`) | `GET/PUT profil/ilgi-alanlari` (`{kodlar}`; kod ↔ katalog kimliği `LiveInterestsService.codes`). Kayıttan önceki seçim bellekte, girişte `saveHeld`. Uç web main'de (`e3899b40f`), sunucuya kurulmadı; kurulana dek kayıt sessizce başarısız | Kısmen (uç sunucuda değil) |
| `updateContact()`, `verifyContact()`, `changePassword()`, `uploadAvatar()` | tasarımdaki tek adımlı akışın ucu yok → `live.yok` (canlıda telefon / e-posta üstteki akışla değişir). Şifre değişiminin ucu yok: satır çizilmez; biyometrik giriş satırı yok (giriş OIDC); avatar düzenleme yok, ad-soyad baş harfleri gösterilir | Yok |
| `accountOperations()`, `addChild()`, `removeChild()` | `GET auth/bursa-hesap/islemler` → `{durumlar: {cocukEkleme, cocukKaldirma, profilDuzenleme, nitelikBasvurusu}}`, her biri `acik` / `yenidenBaglan` / `yakinda` (okunamazsa hepsi kapalı sayılır). Ekleme `POST auth/bursa-hesap/cocuklar {refreshToken, tcKimlikNo, dogumTarihi, sorumlulukBeyani}` (çocuk Bursa Hesabı'nda açılır, güncel liste döner), kaldırma `DELETE auth/bursa-hesap/cocuklar/{id} {refreshToken}` (409 `cocuk_kaldirma.acik_kayit_var`); ikisi de `Idempotency-Key`. Kart ve satır duruma göre form ya da uygulama içi yeniden giriş; kapalıyken ekleme kartı çizilmez, nitelik ekranında yalnız mevcut başvurular; Bursa Hesabı'na bağlantı yok. Çocuk başka veliye bağlıysa 409 `cocuk_ekleme.veli_onayi_gerekli` → veli onayı (`…/cocuklar/onay-istegi*`, `…/onay-istekleri*`, 14 Ara) | Eşlendi |
| `discountTypes()/discounts()/createDiscount()` | `GET indirim/tanimlar` (404 → `indirimlerim`'den türetilir), `GET indirimlerim`, `POST indirim/basvur {indirimId}` | Eşlendi |
| `uploadDiscountDocument()` | `POST dosya/yukle` → imzalı URL'e PUT → `POST dosya/{id}/tamamla` (varlikTipi INDIRIM) | Eşlendi |
| `logout()` | `AuthService.signOutRemote()` → `auth/bursa-hesap/cikis` | Eşlendi |
| `CouponService.wallet()/movements()/redeem()` | `GET bakiyem`, `GET kuponlarim`, `GET bakiye/hareketler`, `POST kupon/ekle {kod}` | Eşlendi |
| `CardService.card()/token()` | `GET profil` (kart yüzü: ad + `kullaniciKodu` → kullanıcı kodu `ABCD-EFGH`, yoksa satır yok; Kart bilgileri: kopyalanabilir kod, `tcNoMaskeli`, `dogumTarihi`; üyelik durumu ve başlangıcı kartta yazmaz) + `POST kartim/kod` (QR + kısa kod) → uç kapalıyken (404) genel hata ekranı ("Tekrar dene") | Eşlendi |

### Bildirim, destek, anket
| Mobil | Canlı | Durum |
|---|---|---|
| `NotificationService.list()` | `GET bildirimlerim?kanal=UYGULAMA_ICI` (kategori süzgeci istemcide); hedef önce `hedefBaglanti` (site yolu → `AppLink`), yoksa `hedefTipi/hedefId`, o da yoksa olay kodu (`KAYIT_BELGE_*`, `IPTAL_TALEBI_*` → Başvurularım) | Eşlendi |
| `readAll()` / `read(id)` / sayaç | `POST bildirimlerim/tumunu-oku`; tek bildirim `POST bildirimlerim/{id}/okundu` (satır açılınca); sayaç `GET bildirimlerim/okunmamis-sayisi`. Eski sunucunun 404'ünde okundu id'leri cihazda (`user.notifications.readIds`) | Eşlendi |
| cihaz push token | `POST/DELETE cihazlar/token` → `LiveDeviceService`, FCM ile (`FirebasePushService`; yalnız canlıda ve Firebase ayarı verilmişse). APNs ve backend'in push gönderimi bekleniyor (`PUSH_BILDIRIM.md`, yalnız yerelde) | Eşlendi |
| `SupportService.categories()/tickets()/submit()` | `GET ticket-kategorileri` (form konuları, sitedeki gibi), `GET ticketlarim`, `POST ticket {kategoriId, konu: başlık, aciklama: mesaj}`, ek → `dosya/yukle` (TICKET) | Eşlendi |
| `SupportService.ticket(id)/reply()` | `GET ticket/{id}` (`VatandasTicketDetayi {ozet, aciklama, mesajlar[{yazarTipi VATANDAS/PERSONEL/SISTEM}]}`), `POST ticket/{id}/mesaj {icerik}`; kapanmış talep 422 `ticket.kapali`. Ekran: Destek › talep satırı → `/profil/destek/{id}` (yazışma + yanıt alanı) | Eşlendi |
| `GamesService.quizQuestions()` (`LiveGamesService`) | `GET icerik/bilgi-yarismasi/sorular?adet=10&dil=tr\|en` (anonim, `no-store`) → düz dizi `[{id, soru, secenekler[4], dogruSecenek, aciklama, kategori, zorluk}]`; yayındaki havuzdan rastgele, İngilizcesi olmayan soru Türkçe döner. Bursa Bilgi Yarışması her oyunda yeni 10 soru ister; hata ya da 10'dan az soru → uygulamadaki 26 soruluk banka. 11 Ara kararıyla uç artık `dogruSecenek`/`aciklama` döndürmüyor (BU'AN Cevapla Kazan cevabı sızmasın): bu alanlar olmadan soru atlanır, oyun uygulamadaki bankayla oynanır (puan BU'AN beyan göreviyle). Uç web main'de (`016e02d53`), sunucuya kurulmadı | Bağlı, kullanılmıyor |
| `faq()` | `GET icerik/sss?kategori=GENEL` (ekran başına kategori: HAVUZ, SPOR_OKULU, TENIS, ETKINLIK, TESIS, UYELIK, ODEME); uç yoksa (eski sunucu) CMS `SSS` bloğu: `icerik/sayfa/sss`, sonra `icerik/anasayfa`. Boşsa bölüm gizli | Eşlendi |
| `SurveyService.pending()/form()/submit()` (`LiveSurveyService`) | `GET anket/bekleyenler` (yalnız şu an yanıtlanabilenler), `GET anket/{gonderimId}`, `POST anket/{gonderimId}/yanit {yanitlar: [{soruId, puan?, metin?}]}`. Tipler: PUAN_1_5 → `puan` 1–5, EVET_HAYIR → `metin` "EVET"/"HAYIR", SECIM → seçeneğin kendisi, ACIK_UCLU → `metin` (sunucu 1000 karakterde keser). Yalnız doldurulan sorular gider (boş alan sunucuda 500 verir); hata 422. Ekran: Profil › Anketler (liste + form, `/profil/anketler/{id}`), Keşfet "Anketler" kısayolu; "N açık" rozeti `stats().openSurveys` (bekleyen sayısı). Genel anketler (`GET anketler/genel`, `POST anketler/genel/{sablonId}/yanit`) aynı ekranda; "N açık" ikisinin toplamı. BU'AN ödülü yanıttaki `buanKazanim` ile (bkz. Anket Kazan); sonuç yüzdeleri yok (site ile aynı) | Eşlendi |

### Hizmetler, satın alma, ödeme, başvurular

Sepet yok (10 Ara 2026): kayıt tek tek alınır, düğme "Satın al". Sunucudaki `rezervasyon` (SepetDto) aynı anda tek kaydı
taşır: `hold()` önce açık kalemleri bırakır, Satın al ekranından ödemeye geçmeden çıkılınca tutulan yer bırakılır
(ödemeye geçildiyse dokunulmaz, süresi dolunca sunucuda boşalır).

| Mobil | Canlı | Durum |
|---|---|---|
| `FacilityService.pools()` | `GET tesisler` (branşı "yüz…" olanlar) | Kısmen |
| `items(facilityId)` | `GET programlar?tesisId=` | Eşlendi |
| `sessions(itemId, from, to)` | `GET programlar/{id}/takvim?tarih=` + `GET programlar/{id}` + `GET profil` + `GET profil/cocuklar` + `POST fiyat/hesapla` (liste fiyatı) | Eşlendi |
| `programConditions(programId, participantId, child)` | `GET programlar/{id}/sartlar?cocukId=` (`KatilimSartlariDto`: maddeler + durum, beyanlar, `belgeTuru`, `beyanBelgeyeDenk`, `eylem`; `ucretMuafiyeti`; `veliKaydi.ucret`). Hata/404 → başvuru ekranı sabit beyan kutularına döner | Eşlendi |
| `joinWaitlist()` | doğrudan uç yok (bekleme `rezervasyon/onayla {beklemeyeDus:true}`; teklifler `bekleme-teklifleri`) | Yok |
| `sportsCatalog()` | `GET spor-dallari` + `donemler` + `kategoriler` + `programlar?sadeceKayitAcik=true` | Kısmen |
| `tennisProducts()` | `GET programlar?sporDali=tenis` | Kısmen |
| `CartService.cart()/hold()/removeItem()/clear()` | `GET rezervasyon` (`rezervasyonBitis` → expiresAt, alan yoksa son yer-tut yanıtı; sunucu saati yanıtın HTTP `Date` başlığından, başlık yoksa cihaz saati), `POST rezervasyon {programId, cocukId?, grupId?, seansId?, beyanlar?, basvuruYanitlari?, onayKabulleri?}` (`beyanlar` = katılım şartlarında işaretlenen kodlar; şart ucu yoksa sabit sağlık/veli/yüzme beyanı) (`seansId` yalnız `kayitModeli=SEANS` programda, ön denetimde de; diğer modellerde sunucu 400 döner), `DELETE rezervasyon/kalem/{id}` (404 = zaten bırakılmış: sunucu eşlik grubunu birlikte siler), clear = açık kalemler tek tek `DELETE rezervasyon/kalem/{id}`. Süre dolunca uygulama yeri silmez; ödeme sürerken de dokunmaz ve Satın al ekranından geri çıkılamaz (onay yarıda kalmasın). Yeri sunucunun dakikalık temizliği bırakır. `SepetDto.rezervasyonBitis`/`sunucuZamani` sunucuda yok (bitiş yer-tut yanıtından, saat `Date` başlığından); `DELETE rezervasyon` çağrısı 11 Ara'da kaldırıldı | Kısmen |
| `checkout()` | `POST rezervasyon/onayla {beklemeyeDus, bakiyeKullan}` + `Idempotency-Key` → ödeme gerekiyorsa `GET odeme/taksit-secenekleri?kayitId=` (hizmet bedeli; 0 ise kartsız `POST odeme/baslat`, kayıt onaylanır). Onay geçtikten sonra ödeme hazırlığı düşerse kayıt oluşmuş sayılır: "Kaydın oluşturuldu ama ödeme başlatılamadı" yazar, Başvurularım açılır (site gibi); veli eşliğinde ödemesi kalan öteki kayıt da hatırlatılır | Eşlendi (discountId yok) |
| `PaymentLauncher.pay()` | kart ekranı → `POST odeme/baslat {kayitId, redirectUri, kart, taksitSayisi: 1}` → `FORM`/`HTML`: sitenin `/odeme/3d/{denemeNo}` ara sayfası (POST `anahtar`) uygulama içi web görünümünde, `YONLENDIR`: `redirectUrl`; site `/odeme?deneme=` adresine dönünce `GET odeme/{id}/durum` (6 deneme, 1–5 sn) | Eşlendi |
| `ApplicationService.list()/cancel()/ticket()` | `GET kayitlarim`, `POST kayitlarim/{id}/iptal`, `POST kayitlarim/{id}/qr` | Eşlendi |

### İçerik, etkinlik, yer, arama
| Mobil | Canlı | Durum |
|---|---|---|
| `HomeService.home()` | yalnız canlı: `icerik/anasayfa` (yoksa `icerik/duyurular`; öğe `baglanti`'sı uygulama ekranına ya da sitedeki sayfaya; `SLIDER` slaytları `icerik.slaytlar` → banner: etiket `sekme`, CTA ilk açılabilir buton, üyelik butonu yalnız misafirde, ton sahneden; aktif kurs öğesi "Kayıt açık · Yerini ayırt") + `programlar?tip=ETKINLIK` (sitedeki vitrin gibi kayıt durumuna bakılmaz; `kategoriTipi` süzgeci, bitiş günü geçmiş elenir) + `tesisler` (izinli konum varsa en yakın koordinatlı tesis + mesafe) + tasarımdaki 8 kısayol (Gençlik Merkezleri → gençlik merkezleri listesi, yakından uzağa); ad oturumdan, okunmamış sayısı `bildirimlerim/okunmamis-sayisi`'nden. "Bugünün Görevleri" ← `buan/gorevler` (yapılabilir olanlar, günlük önce, en çok 4), "Sana Özel Fırsatlar" ← `firsatlar?siralama=ONERILEN` (en çok 6; bitişsiz fırsatta "Süresiz"); boş gelen blok çizilmez. Hikâyeler yeni fırsat, yaklaşan etkinlik, haber ve duyurudan üretilir (`LiveStoryService`); puan, seri ve lig okunamazsa çizilmez; içerik yoksa "burası sakin" kartı | Eşlendi |
| `EventService.feed()` | `GET kategoriler` (tip ETKINLIK) + `GET programlar?tip=ETKINLIK[&kategoriId]` (tarih süzgeci istemcide; kategori kimliği `kategoriId`, yoksa ad eşlemesi; `kategoriTipi != ETKINLIK` elenir; `kategoriId/kategoriTipi` sunucuda yok → ad eşlemesi) | Eşlendi |
| `detail(id)` | `GET programlar/{id}`; başvuru durumu sunucuda yok → oturum açıkken `kayitlarim`'dan: onaylı, ödeme bekleyen ya da belge incelemede → applied; yedek listede → waitlisted; iptal sayılmaz; misafirde istek yok. `tesisSlug` → placeId; kota `kontenjan/kayitliSayisi`; kapak `kapakMedyaId`, yoksa vitrindeki ilk görsel | Eşlendi |
| `CartService.verifyCoupon()` / `checkout(couponCode)` | `POST kupon/dogrula {kod, tutar, programId, cocukId?}` → `{gecerli, indirimTutari, mesaj}` (önizleme, kupon harcanmaz; sunucu kategori/kurum kapsamını `programId`'den çözer). Önizleme, sunucunun kuponu uyguladığı kalemle yapılır: `tutar` o kalemin fiyatı; veli eşliğinde sunucu kodu yalnız velinin kalemine uygular (`cocukId` gitmez), velinin kalemi ücretsizse kodu uyarısız düşürür, bu yüzden kupon satırı gösterilmez. Site `tutar`'a ek dönemleri ve veli ücretini de katar. Onaylamada `kuponKodu`. Sunucu kuponu tam fiyata tek kaleme, sonra bakiyeyi uygular; geçersiz kupon kaydı engellemez. Ekran: Satın al'da "Kupon kodu" satırı + kod sayfası | Eşlendi |
| `ApplicationService.offers()/respondOffer()` | `GET bekleme-teklifleri` (`BeklemeTeklifiDto`, `sonYanitZamani`), `POST bekleme-teklifleri/{id}/kabul\|red` (204); süresi geçen 422 `teklif.yanitlanamaz`. Ekran: Başvurularım › Aktif başında "Yer açıldı" kartları | Eşlendi |
| `ProfileService.documents()/uploadDocument()` | `GET dosya/belgelerim` (`BelgeOzeti`), `dosya/yukle {varlikTipi VATANDAS\|COCUK, cocukId?, belgeTipi?}` → PUT → `tamamla`. Belge kişiye bağlanır; türü ve sahibi eşleşen, taranmış (AKTIF) belge kriterde sayılır. Ekran: Profil › Belgelerim; başvuruda 422 `sepet.uygunsuz` → "Belgelerim'e git" | Eşlendi |
| `apply(id)` | `GET rezervasyon` → açık her kalem için `DELETE rezervasyon/kalem/{id}` (404 = zaten bırakılmış; önceki denemeden kalan kalem de burada gider, bkz. D9) → `GET profil` → `POST rezervasyon {programId, cocukId?, grupId?, seansId?, beyanlar?, basvuruYanitlari?, onayKabulleri?}` → `POST rezervasyon/onayla {beklemeyeDus, bakiyeKullan: false}`. Sonuç: TAMAMLANDI → applied; `odemeBekliyor` + `kayitId` → paymentPending (ödeme hemen başlar, veli eşliğinde velinin kaydı da sırayla); KONTENJAN_DOLDU + `beklemeSirasi` → waitlisted; başka durum hata (`rezervasyon.<durum>`). Onay kesin reddedilirse (4xx) tutulan kalem silinir; sonuç belirsizse (zaman aşımı, 5xx) silinmez, onay sunucuda sürüyor olabilir. Her deneme yeni Idempotency-Key gönderir (site gibi): anahtar yeniden kullanılsaydı yarıda kesilen onayın kaydı 409 `idempotency.isleniyor` verirdi, o da kesin ret sayılır. Mükerrer kaydı tutmadaki program denetimi önler (`kayit.mevcut`, `kayit.odeme_bekliyor`, `kayit.bekleme_listesinde`) | Kısmen (bakiye/kupon yok) |
| `PlaceService.toggleFavorite()` | `GET favorilerim?hedefTipi=TESIS` (detayda, yalnız girişliyken) + `POST favori {hedefTipi: TESIS, hedefId: guid}` → `{basarili, favoride}`; slug → GUID detay yanıtından | Eşlendi |
| `PlaceService.detail()/nearby()` | `GET tesisler/{slug}`; yakınımda ucu yok → `GET tesisler` + telefonda haversine (`enlem`/`boylam`, yarıçap sınırı yok) | Eşlendi |
| `PlaceDetail.contacts` (tesis detayı "İletişim") | `TesisDetayDto.iletisim [{tur, etiket, deger}]` (panel sırası; tür TELEFON/CEP/FAKS/EPOSTA/WEB/WHATSAPP/DIGER). Bağlantı sitedeki kuralla (`panel/shared/iletisim`): telefon/cep → `tel:`, e-posta → `mailto:`, web → yalnız https, WhatsApp → `wa.me/90…`; faks ve diğer düz metin. Etiket yoksa tür adı yazılır; liste boşsa bölüm çizilmez | Eşlendi |
| `SearchService.grouped()/search()` (`LiveSearchService`) | `GET arama` (site ile aynı; gruplar: tesis, havuz, spor okulu, tenis, etkinlik, haber, duyuru, sayfa, SSS, fırsat; `niyet=SAYFA` sayımı), `POST arama/tiklama`; sonuç `yol`u uygulama ekranına, karşılığı yoksa siteye | Eşlendi |
| etkinlik paylaşımı | `https://genclik.bursa.bel.tr/etkinlikler` (sitede etkinlik detay sayfası yok; metin etkinlik adını taşır) | Kısmen |
| `MapService.pins()` (`LiveMapService`) | "Yerler" katmanı `tesisler`'in koordinatlı kayıtlarından; ikon, pin rengi ve çipler tesis kategorilerinden (`kategoriler[].slug`: genclik → gençlik ikonu, spor, tiyatro, sosyal, kultur, galeri; bilinmeyen kategori sunucu adıyla çip, düz iğne; çok kategorili tesis her çipte). "Etkinlikler": bitmemiş `programlar?tip=ETKINLIK`, tesisinin (`tesisSlug`) koordinatına iğnelenir (aynı tesistekiler aralıklı), kategoriler etkinlik kategorilerinden. "Fırsatlar": `firsatlar?boyut=50` + her biri için `firsatlar/{id}` → koordinatlı şube (`subeler[].enlem/boylam`) başına iğne, çipler fırsat kategorilerinden; sonuç 5 dk bellekte. Liste uçunda koordinat yok (N+1 istek); şubesi koordinatsız fırsat haritada yok | Eşlendi |
| tesis "Burada yapabileceklerin" | `programlar?tesisId={guid}&tip=ETKINLIK` → yaklaşan etkinlikler (en çok 5); "Check-in yap" QR Okut'u açar (`tesis-girisi`); görev (BUAN) yok | Kısmen |
| `popular()` | `GET arama/populer` (en çok 8) | Eşlendi |
| `StoryService` (`LiveStoryService`) | ayrı uç yok: yeni fırsat, yaklaşan etkinlik, haber ve duyurudan üretilir; görülenler cihazda | Kısmen |

### Fırsatlar ve BU'AN (3 Ara 2026; web sitesiyle aynı uçlar)
| Mobil | Canlı | Durum |
|---|---|---|
| `OpportunityService.list()` (`LiveOpportunityService`) | `GET firsatlar?kategori=&siralama=&enlem=&boylam=&sayfa=&boyut=` (sayfalı `FirsatOzeti`). Süzgeçler: Yeni → YENI, Bitiyor → BITIS, Yakınımda → YAKIN (konum izni istenir; konumsuz 422 `firsat.konum_gerekli`), Favoriler ve hepsi → ONERILEN. Konum yalnız mesafe için gider, saklanmaz, önbellek anahtarına girmez. Stok boş = sınırsız; bitiş yok = "Süresiz"; iş ortağı logosu `medya/{id}/icerik` | Eşlendi |
| `categories()` | `GET firsatlar/kategoriler` → `[{kategori, firsatSayisi}]`; fırsatı olmayan gizli, en çok fırsatı olan önce; ad ve ikon uygulamada (11 kategori, TR/EN) | Eşlendi |
| `detail(id)` | `GET firsatlar/{id}?enlem&boylam` (konum yalnız izin önceden verilmişse) → açıklama, iş ortağı tanıtımı, şubeler (en yakın önce, adres), nasıl kullanılır, koşullar, son gün, kod geçerlilik saati, kişi başı sınır; oturumla `uygunluk` (uygun değilse sunucu mesajı) ve `aktifTalepId` | Eşlendi |
| `claim(id)` | `POST firsatlar/{id}/talep` (`Idempotency-Key`) → KASADA_QR fırsatta 422 `firsat.qr_ile_kullanilir`: kişi firmanın kasadaki QR'ını okutur (`POST firsatlar/okut`, karar 0010); KISIYE_OZEL_KOD / ORTAK_KOD: kod (`kodQrGosterilir` ise kodun QR'ı da); `sonKullanmaAni` varsa geri sayım. 422 `stok_bitti`, `limit_doldu`, `yas_uygun_degil`, `sure_disi` → sunucu mesajı | Eşlendi |
| `mine()` | `GET firsatlarim?sayfa=1&boyut=100` → AKTIF / KULLANILDI / SURESI_DOLDU; kod yalnız aktif talepte | Eşlendi |
| `setFavorite()` | uç yok → cihazda (`opportunities.favorites`) | Cihazda |
| Fırsat puanlama / "Fırsat Kullan Kazan" | analiz kararıyla kaldırıldı: fırsat kullanımına ya da puanlamaya BU'AN verilmez (site ve mobil) | Kaldırıldı |
| `BuanService.tasks()` (`LiveBuanService`) | `GET buan/gorevler` (oturumla kişi durumu dolar) → Günlük / Haftalık / Tek Seferlik / Özel Kampanyalar. `kisiDurumu`: YAPILABILIR → yapılabilir, ONAY_BEKLIYOR → bekliyor, UYGUN_DEGIL → yaş kilidi, TAMAMLANDI + `sonrakiZaman` → o ana dek sıklık kilidi, TAMAMLANDI → bitti; `siklikTuru/Degeri` → "Haftada 2"; `donemdeTamamlanan/donemHakki` → ilerleme; `AYDA_N` → "Ayda N". Otomatik türler (`otomatik`: ANKET → survey, TESIS_GELIS → qr, ETKINLIK_KATILIM → attend, DAVET → invite, ADIM → steps + `adimEsigi`, UYGULAMA_GIRIS → appLogin) kartta "Otomatik" ve nasıl kazanıldığı, detayda "Yaptım" yok (anket görevinde "Anketlere git"); `gorselUrl` (göreli → API kökü) kart karosu ve detay görseli; `gunlukTavan/haftalikTavan/aylikTavan` → "Sınır: günde en çok N …". Yaş ve sözleşme denetimi sunucuda (Bursa Hesabı) | Eşlendi |
| Uygulamada tamamlanabilen görevler (`BuanMappers.listable`; Keşfet "Bugünün Görevleri" ve Kazan listesi) | `GET buan/mobil-durumu` `etkin` + `buan/gorevler`: `ADIM` (eşiği varsa) ve `UYGULAMA_GIRIS` görevleri yalnız mobil BU'AN açıkken listelenir; adım kartı adım ekranına açılır (Sağlık verisi → `POST buan/adim`). Başlığı adım / uygulama girişi / anket olan `BEYAN` görevi listelenmez (izlenen iş "Yaptım, bildir" ile beyan edilmez; kurum görevi kendi türüyle açmalı). Keşfet'te görev yoksa blok çizilmez (9 Ara 2026) | Eşlendi |
| `completeTask()` | `POST buan/gorevler/{kod}/tamamla {metin?}` → `GorevTamamlamaSonucu`. BEYAN görevi detayda "Yaptım, bildir" (`metinGerekir` ise 10–1000 karakter açıklama; https `baglanti` → "Bağlantıyı aç"). YAZILDI / YAZILACAK → bitti + "+N BU'AN kazandın"; ONAY_BEKLIYOR → panel onayı bekler. 422 `beyan_metni_gerekli`, `donem_hakki_doldu`, `onay_bekliyor`, `yas_uygun_degil`, `merkez_hesabi_yok`, `merkez_reddetti`, `puan_kapali` → sunucu mesajı | Eşlendi |
| `transactions()` | `GET buan/gorevlerim?sayfa&boyut=20` → geçmiş, sayfa imleci; satırda durum (Onay bekliyor / Yükleniyor / Reddedildi + gerekçe / Yüklenemedi). Bu sistemde harcama yok → canlıda Harcama süzgeci gizli. Geçmiş oturum ister | Eşlendi |
| `points()` | `GET puanlarim?sayfa&boyut=20` → Profil › Puanlarım: `kazanilanToplam` (kişinin kendi yazılmış puanı), `bekleyenToplam`, satırlar BU'AN görevi ya da "Program tamamlama", `cocukId` dolu satır "Çocuğunun hesabına"; sonraki sayfa `sayfa × boyut < toplamKayit`. Bakiye Bursa Hesabı'nda: hediye pazarı açıkken (`hediye-pazari` etkin) `GET hediye-bakiyem` → `harcanabilir` özette "Bakiyen"; kapalıysa ya da okunamazsa "Toplam bakiyen Bursa Hesabı cüzdanında." notu | Eşlendi |
| `BuanTasksService.spinStatus()/spin()` (`LiveBuanTasksService`) | `buan/gorevler` içindeki SANS görevi: dilimler `sansDilimleri`; çevirme `POST buan/gorevler/{kod}/tamamla` (dilim ve tutar sunucuda seçilir, `dilimSirasi` 0 tabanlı) | Eşlendi |
| İzle Kazan: `currentVideo()/videoHeartbeat()/completeVideo()` | `VIDEO_IZLE` görevi: `POST buan/gorevler/{kod}/izleme` → izleme token'ı, `enErkenTamamlamaAni`, `sonGecerlilikAni`; `POST …/izleme/tamamla {izlemeToken}`. Oturum yerelde göreli ömürle tutulur (cihaz saati kaysa da), `izleme_gecersiz`/`izleme_suresi_doldu` → bir kez yeni oturum; `izleme_erken` → kalan süre sonra bir kez daha. Yaş kilidi ileri sarmayı engellemez | Eşlendi (11 Ara) |
| Cevapla Kazan: `activeQuiz()/answer()/completeQuiz()` | `BILGI_YARISMASI` görevi: `POST buan/gorevler/{kod}/yarisma` → `{yarismaToken, sorular[], azamiCevapSaniye, okumaPayiSaniye, …}` (soruların hepsi başta, doğru şık gelmez); `POST …/yarisma/cevap {yarismaToken, soruId, secenek 0–3\|null, sureMs}` → `{dogru, dogruSecenek, aciklama?, sureAsildi}`; `POST …/yarisma/tamamla` → `GorevTamamlamaSonucu`. Cevap başarısızsa şık kilitli kalır; 409 bir kez yeniden gönderilir; `yarisma_gecersiz`/`yarisma_suresi_doldu` → "Yeniden başlat". Görev `?gorev=kod` ile açılır, bilinmeyen kod varsayılana düşer. Uçlar web main'de (`016e02d53`), sunucuya kurulmadı | Eşlendi (11 Ara) |
| Çek Kazan / Fikrin ile Kazan: `reportTypes()/myReports()/submitReport()` | `FOTOGRAF` / `FIKIR` görevi (`turVerisi`: konular, tema). Fotoğraf önce `BUAN_FOTOGRAF` belgesi: `dosya/yukle` → PUT → `dosya/{id}/tamamla` (jpeg/png/webp, sunucu yeniden kodlar ve EXIF'i siler; 409 `dosya.tamamlama_suruyor` ve 503 `dosya.mesgul` → aynı belgeyle bir kez yeniden dene); sonra `POST buan/gorevler/{kod}/tamamla {metin, konu, belgeId?, konum?}` → panel onayı. Konum yalnız kullanıcı açarsa gider. Gönderilerim `GET buan/gorevlerim?tur=FOTOGRAF\|FIKIR`. Uçlar web main'de (`016e02d53`), sunucuya kurulmadı | Eşlendi (11 Ara) |
| Anket Kazan (`SurveyService.submit()`) | `POST anket/{gonderimId}/yanit` ve `anketler/genel/{sablonId}/yanit` cevabındaki `buanKazanim {tutar, durum}` → "+N BU'AN" rozeti ve bildirim; aynı şablona bağlı ANKET kuralı varsa yalnız o öder (en özgül kural). Alan yoksa rozet çizilmez. Alan web main'de (`016e02d53`), sunucuya kurulmadı | Eşlendi (11 Ara) |
| `streak()` | `GET buan/seri` (oturumlu; web ve uygulama girişine ortak) → `BuanStreak`: `gun` → gün sayısı (bugün girilmediyse dünle biten seri), `hafta[] {tarih, girildi, bugun}` → yedi nokta (pazartesi–pazar), `bonusGunu`/`bonusPuani` (0 ya da null → bonus yok). BU'AN üst kartındaki seri satırı ve Keşfet başlığındaki seri çipi (`HomeFeed.streak`) buradan; okunamazsa ya da uç 404 → satır ve çip çizilmez. Gün, site `buan/gunluk-giris` ya da uygulama `buan/uygulama-girisi` ile yazılır | Eşlendi |
| `level()` | `GET buan/seviye` → `BuanLevel`: `seviye`, `ad`, `sonrakiAd`, `sonrakineKalan`, `ilerleme` (0–1, bütün yol), `seviyeler[].ad` → çubuğun altındaki adlar. BU'AN üst kartındaki seviye pill'i ve profil başlığındaki seviye çipi. Seviye bu sitede kazanılan puanın yerel toplamıdır (görev + seri + program tamamlama) | Eşlendi |
| `badges()` | `GET buan/rozetler` → `BuanBadge`: `ad`, `aciklama`, `ikon` (sitenin ikon kataloğu → uygulama ikonu, karşılığı yoksa yıldız), `kazanildi`, `kazanmaAni`; kilitli rozetin koşul metni ekranda `kosulTuru` + `kosulKazanimTuru` + `mevcut/hedef`'ten kurulur ("7 / 10 farklı merkez"; site metinleriyle aynı) | Eşlendi |
| `leaderboard()/joinLeague()/leaveLeague()` | `GET buan/lig?kapsam=GENEL\|ILCE\|ARKADAS` → `BuanLeague` (kademe, üst/alt kademe, yükselme/düşme sayısı, `haftaSonu` → sezon sayacı, `siralama` ilk 50, `ben`, `yukselmeyeKalan`, `ilceler`); bölgeler satırların `bolge` alanından (`serverZones`). İlçe sıralaması kişinin kendi ilçesidir (gezilmez). Katılım açık rızayla: `KATILMIYOR` → üstte "Lige katıl" kartı (ilçe + "Ad S." onayı → `POST buan/lig/katilim {onay: true, ilceKodu}`) ve başlangıç kademesinin önizlemesi, kapsam sekmeleri gizli; `VELI_ONAYI_GEREKLI` / `UYGUN_DEGIL` → bilgi kartı; katılana listenin altında "Lig katılımın" (ilçe ayda bir, `ilceDegisebilirAni`; "Ligden ayrıl" → `DELETE buan/lig/katilim`); `etkin: false` → "Lig şu anda kapalı". Keşfet lig kartı `kapsam=GENEL`'den, yalnız katılana. Veli için çocuk ligi `buan/lig/cocuklar` + `…/{id}/katilim` POST/DELETE (Lig ekranında veli bölümü, 11 Ara) | Eşlendi |
| `wallet()` | uç yok: puan Bursa Hesabı cüzdanına yazılır. BU'AN üst kartında pazar açıkken `hediye-bakiyem.harcanabilir`, kapalıyken `puanlarim.kazanilanToplam`; ikisi de okunamazsa yer tutucu | Kısmen |
| Pazar / Hediyelerim | `hediye-pazari` (`etkin`), `hediyeler`, `hediyeler/{id}`, `POST hediyeler/{id}/al` (`Idempotency-Key`), `hediye-bakiyem`, `hediyelerim`; pazar kapalıyken iki yol Keşfet'e döner | Eşlendi |
| Davet / merkeze geliş | `GET buan/davet-baglantim`, `POST tesis-girisi` | Eşlendi |

## Varsayımlar (`TODO(varsayım)` kodda)

Havuz = branşı "yüz" içeren tesis; yaş kuralları ve yüzme beyanı (`YUZME_BILEN`) sabit; rezerv süresi 5 dk, bitiş
yer-tut yanıtındaki `rezervasyonBitis` (`SepetDto`'da alan yok); ödeme dönüş adresi `ApiConfig.paymentReturnUrl`
(`/odeme/donus`, sitenin rotası); tenis = `sporDali=tenis`; etkinlik kategorisi ada göre (`ProgramOzetDto`'da `kategoriId` yok); yer id = slug;
bildirim kategorisi `olayKodu`'ndan sezgisel; destek türü
kategori adından; indirim belgesi `varlikId=hakId` ile bağlanır; profil sayaçları `kayitSayisi` + listelerden türetilir;
çocuk listesi girişte ve Çocuklarım'dan (`cocuklar/yenile`) merkezle eşitlenir; hesap silme destek kaydıyla istenir.

Backend'den istenenler `BACKEND_EKIBI_TALEPLER.md`'de; mobilde bekleyenler `MOBIL_EKSIKLER.md` §D.

## Çalıştırma ve doğrulama

```bash
flutter run -d <android-cihaz>   # varsayılan canlı; mock için --dart-define=BACKEND=mock
```

Canlı sunucuda ve cihazda henüz denenmeyenler: `MOBIL_EKSIKLER.md` §E.
