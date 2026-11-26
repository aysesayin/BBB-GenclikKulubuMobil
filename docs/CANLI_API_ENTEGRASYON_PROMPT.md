# PROMPT — Mobil uygulamayı canlı Gençlik Kulübü API'sine bağlama

> Bu dosya, mobil uygulamada mock verinin yerine **https://genclik.bursa.bel.tr** (test dönemi; üretimde
> `bbbgenclikkulubu.com`) API'sini bağlayacak ajana verilecek görev tanımıdır. Aşağıdaki "Gerçekler" bölümü
> canlı sistem ve `bbbgenclikklulubu-web/bbb-bbbgenclikkulubu` deposu incelenerek yazıldı (26 Kas 2026).

---

## Rol

Sen, Flutter (Dart 3.10, MVVM + Repository, Dio, freezed, get_it, go_router) ve .NET 10 modüler monolit
(EF Core, JWT, RFC 9457 ProblemDetails) konusunda kıdemli bir entegrasyon mühendisisin. Görevin, mobil
uygulamanın **ekranlarına, modellerine ve ViewModel'lerine dokunmadan**, veri katmanına canlı API'yi
konuşan bir **uyarlayıcı (anti-corruption) katmanı** eklemek; eşlenemeyen alanları dürüstçe listelemek.

## Depolar

- Mobil: `C:\Users\ayse.sayinersoy\Documents\GitHub\BBB-GenclikKulubu` — bağlayıcı kurallar `docs/ARCHITECTURE.md`
  (URL'ler yalnız `lib/core/network/api_endpoints.dart`, dosya ≤ 300 satır, widget'ta sabit metin yok, ViewModel başına test).
  Mock sözleşmeleri `assets/mock/*.json`; servisler `lib/data/services/*`; repository'ler `lib/data/repositories/*`.
- Canlı backend kaynak kodu (yalnız OKU, değiştirme): `C:\Users\ayse.sayinersoy\Documents\GitHub\bbbgenclikklulubu-web\bbb-bbbgenclikkulubu`
  — kök `CLAUDE.md`, `docs/backend/CLAUDE.md`, `docs/entegrasyon/hesap-bursa.md`, `docs/backend/belediye-spor-nihai-plan-v8.md`
  (şema ve iş kuralı gerçek kaynağı), controller'lar `src/Modules/<Modül>/GenclikKulubu.Modules.<Modül>.Api/Controllers`,
  DTO'lar `…/Application/Dtos`. Uç ve DTO'ları **koddan doğrula**; faz belgeleri gerçekle uyuşmayabilir.
- Yerel .NET backend (`BBB-GenclikKulubu/backend`) mock sözleşmesinin birebir uygulamasıdır; canlı API ile **farklı** bir
  sözleşmedir. Bu görevde ona dokunma; yalnız karşılaştırma için kullan.

## Gerçekler (canlı API — doğrulanmış)

1. **Taban adres:** `https://genclik.bursa.bel.tr/api/v1`. Tek alan, `/yonetim/` ve `/depo/` aynı alanda. CORS yok →
   web derlemesi başka kökenden (GitHub Pages) çağıramaz; doğrulama Android/iOS/masaüstü ya da yerel proxy ile.
2. **Zarf YOK.** Başarılı yanıt düz JSON gövdesidir. Hatalar RFC 9457 `ProblemDetails`:
   `{type, title, status, kod, detail?, errors?{alan:[mesaj]}}` (`kod` = makine kodu, ör. `otp.cok_sik_istek`).
   Mobil `DioClient` bugün `{success,data,message,errors,meta}` zarfı bekliyor → zarfsız mod gerekli.
3. **Sayfalama:** istek `?sayfa=&boyut=` (varsayılan 20, en çok 100); yanıt
   `{kayitlar:[], sayfa, boyut, toplamKayit, toplamSayfa, oncekiSayfaVarMi, sonrakiSayfaVarMi}`.
4. **İsimlendirme:** yollar Türkçe kebab-case çoğul, alanlar Türkçe camelCase (`ad`, `aciklama`, `aktifMi`, `sporDaliAdi`),
   id'ler GUID (v7), enum'lar `UPPER_SNAKE_CASE` (`KIRALAMA`, `ETKINLIK`, `HEPSI`), tarihler ISO 8601.
5. **Kimlik:** Vatandaş girişi **yalnız hesap.bursa.bel.tr (OIDC)**. `Kimlik:YalnizMerkeziGiris=true` → `auth/kayit`,
   `auth/otp-gonder`, `auth/otp-dogrula`, `auth/giris`, `profil/cocuk`, telefon değişikliği **404**. Akış:
   `POST auth/bursa-hesap/baslat {kayit:bool}` → `{yetkilendirmeAdresi}` (PKCE sunucuda) → tarayıcı → merkez
   `/giris/donus?code&state`'e döner → `POST auth/bursa-hesap/callback {kod, durumJetonu}` →
   `TokenYaniti {accessToken, accessTokenBitis, refreshToken, refreshTokenBitis, oturumId}`.
   Yenileme `POST auth/token-yenile`, çıkış `POST auth/bursa-hesap/cikis` → `{cikisAdresi}`. JWT HS256, access 15 dk,
   refresh 30 gün, `ClockSkew=0`. Başlık `Authorization: Bearer`.
   **Mobil boşluğu:** `MerkeziKimlik:RedirectUri` tek ve sabittir (sitenin `/giris/donus` adresi); özel şema ya da
   uygulama bağlantısı kayıtlı değil. Mobilde ya (a) sistem tarayıcısı/Custom Tab ile site adresine dönüşü
   **uygulama bağlantısı (App Links / Universal Links)** olarak yakalarsın ya da (b) backend ekibinden mobil için ikinci
   `redirect_uri` ister. Kodu (a) varsayımıyla yaz, (b)'yi talep listesine koy.
6. **Hız sınırı:** kimlik uçları sıkı (`Guvenlik:RateLimit:kimlik`), genel gevşek; OTP telefon başına 5 sn. Canlıya
   döngüde istek atma; sözleşme fikstürlerini bir kez kaydet.
7. **Captcha:** `GET captcha/client-ayari` → `{aktifProvider:"YOK"|…, siteKey, korunanFormlar}`; şimdilik `YOK`.
8. **Veri durumu:** test ortamında `programlar`, `tesisler` listeleri **boş** (0 kayıt); `kategoriler`, `spor-dallari`,
   `diller`, `takvim`, `icerik/anasayfa` dolu. Demo veri için backend ekibine talep gerekir; sen fikstürleri
   mevcut şemadan ve DTO kodundan üret.
9. **Güvenlik/KVKK:** `kurum_id` yanıtta yok; TC saklanmaz (kişi merkez `sub`'u ile tanınır). Uygulama TC/parola
   toplamaz; mevcut TC'li giriş ve kayıt ekranları canlı modda **gizlenir** (OIDC düğmesi kalır).

## Alan eşlemesi (mobil → canlı)

| Mobil alan | Canlı uçlar | Durum |
|---|---|---|
| Hizmetler: havuz / spor okulu / tenis katalogu | `GET tesisler` (+`{slug}`, `{id}/hizmetler`), `GET spor-dallari`, `GET kategoriler`, `GET programlar` (+`{id}`, `slug/{slug}`, `{id}/dersler`), `GET programlar/{id}/takvim`, `GET takvim`, `GET donemler`, `GET egitmenler/{id}` | **Eşlenir** |
| Seanslar / kontenjan | `programlar/{id}/takvim`, `GET kayitlarim/kalan-hak/{programId}`, `GET rezervasyon/on-denetim` | Eşlenir |
| Sepet (5 dk hold) | `GET rezervasyon`, `POST rezervasyon` (yer tut), `DELETE rezervasyon/kalem/{id}`, `GET rezervasyon/kalem/{id}/basvuru|onaylar`, `POST rezervasyon/onayla` | Eşlenir |
| Ödeme (3D) | `POST odeme/baslat` → `{odemeAdresi}`; `GET odeme/{id}/durum`; `POST fiyat/hesapla` | Eşlenir (tarayıcıda açılır) |
| Başvurularım | `GET kayitlarim`, `{id}/katilimlarim`, `{id}/basvuru` (GET/PUT), `{id}/onaylar`, `POST {id}/iptal`, `POST {id}/qr` | Eşlenir |
| Bekleme listesi | `GET bekleme-teklifleri`, `POST {id}/kabul|red` | Eşlenir |
| Telafi / iade | `telafi/taleplerim`, `telafi/talep`, `iade/taleplerim`, `iade/hesapla/{kayitId}`, `iade/talep` | Eşlenir (mobilde ekran yok → yalnız servis) |
| Kuponlarım / cüzdan | `GET bakiyem`, `GET bakiye/hareketler`, `GET kuponlarim`, `POST kupon/ekle`, `POST kupon/dogrula` | Eşlenir |
| İndirim başvurusu | `GET indirimlerim`, `POST indirim/basvur`; belge `POST dosya/yukle` + `{id}/tamamla`, `GET dosya/belgelerim` | Eşlenir |
| Profil | `GET/PUT profil`, `PUT profil/dil`, `GET profil/cocuklar`, `POST auth/bursa-hesap/cocuklar/yenile`, `GET profil/oturumlar` (+DELETE, `digerlerini-kapat`), `GET profil/giris-baglantilari`, `GET karnem` | Eşlenir (TC maskesi yok: alan gelmez) |
| Onaylar / yasal metinler | `GET onay-metinleri`, `GET/POST profil/onaylar` | Eşlenir |
| Bildirimler | `GET bildirimlerim`, `GET/PUT bildirim-tercihlerim` | Eşlenir (read-all yok → yerelde işaretle) |
| Destek | `POST ticket`, `GET ticketlarim`, `GET ticket/{id}`, `POST ticket/{id}/mesaj`, `GET ticket-kategorileri` | Eşlenir (SSS ucu yok) |
| Anketler | `GET anket/bekleyenler`, `GET anket/{id}`, `POST anket/{id}/yanit` | Eşlenir |
| Puanlama / favori | `POST degerlendirme`, `GET degerlendirme/{tip}/{id}`, `GET degerlendirmelerim`, `POST favori`, `GET favorilerim` | Eşlenir (hedef: program/tesis) |
| Etkinlikler | `kategoriler` (tip `ETKINLIK`) + `programlar?kategoriId=` + takvim; başvuru = rezervasyon/kayıt | Kısmen (etkinlik = program) |
| Ana sayfa / içerik | `GET icerik/anasayfa`, `icerik/haberler`, `icerik/duyurular`, `icerik/sayfa/{slug}`, `icerik/menu/{konum}`, `GET tema`, `diller`, `aktif-dil`, `aktif-dil/sozluk` | Kısmen (bloklar CMS'ten) |
| Dil | `GET diller`, `aktif-dil`, `PUT profil/dil` | Eşlenir (tr/en/ar…) |
| **BUAN** (cüzdan, görevler, ödül, lig, rozet, çark, QR check-in, adım, video, quiz, davet, oyunlar) | Bu API'de **yok**. Puan `hesap.bursa.bel.tr` puan modülünde tutulur; Gençlik Kulübü program tamamlanınca `puan/kazanim-dogrudan` yazar. | **Mock kalır**; hesap API talebi |
| **Fırsatlar** (claim, kod, PNR), **harita pinleri**, **hikâyeler**, **üye kartı dönen QR**, **fotoğraf raporu**, **davet kodu**, **cihaz token (FCM)** | Karşılığı yok (`kayitlarim/{id}/qr` kayıt bazlı QR'dır, üye kartı değil) | **Mock kalır**; talep listesi |

## Yapılacaklar (sırayla)

1. **Ağ çekirdeği**
   - `ApiConfig`: `--dart-define=BACKEND=mock|local|live`; `live` → `https://genclik.bursa.bel.tr/api/v1`
     (`ORNEK` yer tutucularını bununla değiştir; prod/staging ayrımı `ENV` ile kalır). URL'ler yalnız `api_endpoints.dart`'ta:
     canlı yollar `LiveEndpoints` sınıfında ayrı tutulur.
   - `DioClient`: `envelope: false` desteği (düz gövde → `Success(data)`), `ProblemDetails` → `ServerException(serverMessage: title,
     code: kod, fieldErrors: errors)`; 401'de `auth/token-yenile {refreshToken}` ile yenileme (`accessTokenBitis`'e göre
     **önden** yenile, `ClockSkew=0`), başarısızsa oturumu düşür.
   - Sayfalama: `SayfaliSonuc` → mevcut `PageMeta` eşleyici (`toplamKayit` → `total`).
   - Kimlik: `LiveAuthService` — `baslat` → sistem tarayıcısı (`flutter_web_auth_2` ya da `app_links` + `url_launcher`,
     paket eklenebiliyorsa) → `callback` → `AuthSession` (mevcut model). `oturumId` ve `refreshTokenBitis` güvenli depoda.
     Android `intent-filter` ve iOS associated domain: `genclik.bursa.bel.tr/giris/donus` (TODO(varsayım): backend ekibi
     `.well-known/assetlinks.json` / `apple-app-site-association` yayınlamalı).
2. **Uyarlayıcılar** — her mevcut servis arayüzü için `lib/data/services/live/live_<x>_service.dart`: canlı DTO'yu
   (Türkçe alanlar) **mevcut freezed modele** çevirir; eksik alanlar için modeldeki `@Default` kullanılır, modele alan
   eklenmez. DI modülleri `BACKEND` değerine göre mock/local/live uygulamayı bağlar; **alan bazlı bayrak**
   (`LiveFeatures.services/profile/notifications/content/events/support/surveys` = true, `buan/opportunities/map/
   stories/card/referral/photoReports` = false → bu alanlar her modda mock interceptor'dan yanıtlanır).
3. **Ekran davranışı canlı modda:** TC/parola/OTP giriş ve kayıt adımları gizlenir, tek "Bursa Hesabı ile giriş" düğmesi;
   profilde TC satırı gizlenir; çocuk ekleme düğmesi "Bursa Hesabı'nda yönet" bağlantısına dönüşür; BUAN ve Fırsatlar
   sekmelerinde "Yakında" rozeti yerine mock veri **demo** etiketiyle kalır (ürün kararı: kullanıcıya sor, varsayılan demo etiketi).
4. **Testler:** her uyarlayıcı için eşleme testi (`test/data/services/live/*_test.dart`) — `assets/live_fixtures/*.json`
   fikstürleri canlı yanıttan bir kez kaydedilir (kişisel veri içermeyen uçlar) ya da DTO kodundan üretilir; ViewModel
   testleri değişmez. `flutter analyze` temiz, 500 mevcut test yeşil kalır.
5. **Doğrulama:** `flutter run -d <android|windows> --dart-define=BACKEND=live`; giriş akışı tarayıcıda, katalog ve
   içerik uçları canlı; ağ günlüğünde 4xx/5xx yok. Canlı veride program yoksa boş durum ekranları doğru görünmeli.
6. **Rapor:** `docs/CANLI_API_ESLEME.md` — uç bazında eşleme tablosu, her `TODO(varsayım)`, ve **backend ekibine talep
   listesi**: mobil `redirect_uri`/uygulama bağlantısı dosyaları; cihaz token ucu (FCM); bildirim okundu ucu; SSS ucu;
   fırsatlar / harita / hikâyeler / üye kartı QR / fotoğraf raporu modülleri; BUAN için hesap puan API'sine mobil erişim
   (ya da Gençlik Kulübü üzerinden vekil uç); test ortamına demo program/tesis verisi; CORS (web test derlemesi için
   yalnız test ortamında).

## Kırmızı çizgiler

- Canlı API'de `yonetim/*` uçlarına istek atma; yalnız vatandaş uçları. Sır, token, telefon, TC günlüğe yazılmaz,
  commit edilmez, bu rapora yazılmaz.
- Mevcut mock modu ve yerel backend modu bozulmaz: `BACKEND=mock` varsayılan, 500 test geçer.
- Uydurma uç yok: controller'da görmediğin yolu kullanma; emin değilsen "eşlenemedi" yaz.
- Canlı sistemde kayıt oluşturma / ödeme / iptal gibi yazma işlemleri **yalnız** kullanıcının verdiği test hesabıyla ve
  kullanıcı onayıyla; otomatik testlerde asla.
- Dosya ≤ 300 satır; widget'ta sabit metin yok (yeni metinler `lib/l10n/parts/*_tr.arb` + `_en.arb`, `dart run tool/codegen.dart`).

## Teslim ölçütü

`BACKEND=live` ile uygulama açılır, Bursa Hesabı ile giriş yapılır, hizmet katalogu / sepet / başvurular / profil /
bildirimler / destek / anket ekranları canlı veriyle çalışır; BUAN ve Fırsatlar demo etiketiyle mock'tan sürer;
`docs/CANLI_API_ESLEME.md` eksiksizdir; tüm testler ve analiz yeşildir.
