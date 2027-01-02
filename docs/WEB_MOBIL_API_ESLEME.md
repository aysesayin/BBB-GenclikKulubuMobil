# Web ↔ Mobil API Eşlemesi (11 Ara 2026; 14–15 Ara güncellemeleri)

Karşılaştırılan sürümler: backend `bbb-bbbgenclikkulubu` **main `051d8f2e`** (v0.44.0 sonrası; controller kodu), web vatandaş
sitesi `panel/site` (`api.get/post/put/del` çağrıları) ve mobil `main` çalışma ağacı (`LiveEndpoints.*` kullanımları).
Eşleme yöntem + yol üzerinden yapıldı. Panelin `/yonetim/**` uçları (465) vatandaş uygulamasının kapsamı dışında.
Önceki sürümler: 30 Kas (v0.41.5), 7 Ara (v0.44.0). Tablolar betikle üretildi: controller'lar taranır, her yolun mobilde
hangi dosyada kullanıldığı yazılır.

**Mobil:** ✅ bağlı (bir servis çağırıyor)

§1 ile §2 ayrımı betiğin gördüğü site çağrılarına göredir. Site bazı uçları generic (`api.get<T>(…)`) ya da
sabitle çağırdığı için §2'deki bazı uçları da kullanıyor; ayrım kesin değil, mobilde ikisi de bağlı.

## 2 Oca güncellemesi: e-fatura ve iade koşulu

- Ödeme ön bilgisi her açılışta okunur: `GET odeme/taksit-secenekleri?kayitId=` ya da `GET aidatlarim/odeme-bilgisi` (`iadeKosulu`,
  `faturaAdresiGerekli`). Adres eksikse kart alanlarından önce adres formu açılır; başlatmadaki 422 `odeme.fatura_adresi_gerekli` de aynı formu açar.
- `iadeKosulu`: ayrı, işaretsiz kutu; işaretlenince gövdede `iadeKosuluOnayi: true`. Bilinmeyen `metinKodu`'nda kutu çizilmez, onay gitmez.
- `GET` / `PUT auth/bursa-hesap/profil/fatura-adresi*`: adres saklanmaz, günlükte maskelenir.
- `GET faturalarim` Başvurularım kartında ve aidat geçmişinde; PDF (`faturalarim/{id}/pdf`) telefonun paylaş / aç penceresine verilir, geçici dosya silinir.
- `GET onay-metinleri/yasal/IPTAL_IADE`: "Koşullar" bağlantısı; 404 ise çizilmez.
- **Kurumda e-fatura ve "Onay zorunlu", bu sürüm mağazaya çıkmadan açılmamalı: eski sürüm zorunlu onayda ödeme başlatamaz.**

## 30 Ara güncellemesi: ödeme onayı (backend PR 29, main'de değil)

Proje kararı 0016, sözleşme `mobil-program-kayit.md` §12:

- `GET onay-metinleri/odeme?programId=` (aidatta `?aidat=true`): kart ekranında "Ödeme öncesi onaylar"; her metne ayrı kutu ve
  "Oku". Liste boşsa ya da alınamazsa (eski sunucuda 404) ekran eskisi gibi çalışır.
- `POST odeme/baslat` ve `POST aidatlarim/odeme`: onaylananlar `onayMetniIdler` ile gider; onay istenmediyse alan gönderilmez.
- 422 `odeme.onay_eksik` / `onay.gecersiz_metin`: liste yeniden istenir, kutular sıfırlanır, form açık kalır.
- İsteğe bağlı izinler (`profil/onaylar/istege-bagli`) ve yasal sayfalar (`onay-metinleri/yasal`, `…/yasal/{tip}`) mobilde yok
  (`MOBIL_EKSIKLER.md` B40).

## 15 Ara güncellemesi (main `bfc56eea7`)

BU'AN Cevapla Kazan (`buan/gorevler/{kod}/yarisma`, `…/yarisma/cevap`, `…/yarisma/tamamla`) ve soru havuzu
(`icerik/bilgi-yarismasi/sorular`) `016e02d53` ile, ilgi alanları (`profil/ilgi-alanlari` GET/PUT) `e3899b40f` ile web
main'e birleşti; 15 Ara'da GitHub'a gönderildi, sunucuya kurulmadı. Hepsi mobilde bağlı. Soru havuzu doğru şıkkı
döndürmez (karar D3); Bilgi Yarışması oyunu uygulamadaki bankayla oynanır. Öteki commit'ler site ve sunucu ayarı.

## 14 Ara güncellemesi (main `13548004`)

11 Ara'dan (`051d8f2e`) bu yana backend'e 120 commit girdi. Controller'lardaki uç sayısı 743'ten 917'ye çıktı. Yeni
uçların 163'ü yönetim (`/yonetim/**`) ucu ve kapsam dışı. Aşağıdaki tablolar 11 Ara taramasından; bu bölüm farkı yazar.

**Yeni vatandaş uçları (13), hepsi mobilde bağlı:**

| Uç | Mobilde | Karar |
|---|---|---|
| `GET rezervasyon/istenen-belgeler?programId&cocukId` | ✅ Başvuru formu "İstenen belgeler" (dosya hemen `varlikTipi=KAYIT` yüklenir, yer tutmada `istenenBelgeler {sartId: belgeId}`) | proje 0013 |
| `GET kayitlarim/{id}/belgeler` | ✅ Başvuru ayrıntısı "İstenen belgeler" (karar, personel notu) | proje 0013 |
| `PUT kayitlarim/{id}/belgeler/{kayitBelgesiId}` | ✅ Geri çevrilen belgeye "Yeni dosya yükle" | proje 0013 |
| `POST kayitlarim/{id}/iptal-talebi` | ✅ Ödemeli kayıtta "İptal et" → iptal talebi formu (açıklama, isteğe bağlı belge `varlikTipi=IPTAL_TALEBI`) | proje 0014 |
| `POST kayitlarim/{id}/iptal-talebi/geri-cek` | ✅ Başvurularım "Talebi geri çek" | proje 0014 |
| `POST auth/bursa-hesap/cocuklar/onay-istegi` (+ `/{id}/durum`, `/{id}/kod-gonder`, `/{id}/kod`, `DELETE /{id}`) | ✅ Çocuk eklerken diğer velinin onayı (409 `cocuk_ekleme.veli_onayi_gerekli`) | hesap 0005 / ortak 0057 |
| `POST auth/bursa-hesap/cocuklar/onay-istekleri` (+ `/{id}/onayla`, `/{id}/reddet`) | ✅ Çocuklarım'da gelen onay istekleri | hesap 0005 / ortak 0057 |

**Kaldırılan uçlar (2):** `GET iade/hesapla/{kayitId}` ve `POST iade/talep`. Ödemeli kaydın iadesi artık iptal talebiyle
istenir (proje 0014). Mobilde "İade iste" kaldırıldı. `GET iade/taleplerim` duruyor; ayrıntıda yalnız liste olarak görünür.

**Değişen sözleşmeler:**

- `KayitDto`: `iptalOnayGerekir`, `iptalTalebi`, `iptalTalebiGonderilebilir`, `iptalEngeli`, `belgeDurumu`,
  `belgeYuklemeBitis` eşlendi. Yeni durum `BELGE_INCELEMEDE` ("Belgeler inceleniyor").
- `kayitlarim/{id}/iptal-onizleme`: `paraIadesiAyricaTalepEdilir` kalktı. Yerine `onayGerekir`, `sureGecmis`,
  `kurumIadeYontemi`, `bekleyenTalep` ve `iptalTalebiGonderilebilir` geldi; hepsi eşlendi. Ödemeli kayıtta
  `POST …/iptal` 409 `kayit.iptal_onay_gerekir` döner; mobil önizlemeye bakıp talep formunu açar.
- `onay-metinleri`, `GET/POST profil/onaylar`: `?programId=` ile programın kurumunun metinleri gelir (proje 0015).
  Başvuru formundaki onay kapısı ve Onaylarım (`/profil/onaylarim?program=`) programı geçirir.
- `GET profil`: `kullaniciKodu` profil başlığında `ABCD-EFGH` biçiminde gösterilir.
- `GET profil`: `kartRengi` (30 Ara) üye kartının rengi: `BURSA` (varsayılan), `BEYAZ`, `MOR`, `TURKUAZ`, `LACIVERT`,
  `MERCAN`, `GECE`. Renk değerleri siteyle ortak (`lib/core/theme/card_palette.dart`); yeni kod eklenirse eski sürümler
  Bursa yeşili çizer.
- `puan-hareketlerim`: `kaynak` alanı geldi. `kampanya_iptal` → "Kampanya geri alındı". Başlıksız kampanya
  satırında "Puan kampanyası" yazar (ortak 0058).
- Bildirimler: `IPTAL_TALEBI_*` olaylarının hedefi `/hesabim/basvurular` (zaten eşliydi). `KAYIT_BELGE_*` olayları
  bağlantısız gelir; mobil olay kodundan Başvurularım'a açar.
- Mobilin kullanmadığı ekler: `favorilerim` satırında `hedefYolu` (mobil favoriyi yalnız tesis detayında okur);
  program listesinde `sporOkulu` filtresi, `sporOkuluMu`, `donemId`, `cinsiyetler`, `tesisId`/`tesisSlug`,
  `seansGunleri`/`seansSaatleri`, `kdvOrani`; `GET tema` → `siteBilgileri`.

## Özet

| Küme | Uç | Mobilde bağlı | Eksik |
|---|---|---|---|
| **Web sitesinin kullandığı vatandaş uçları (§1)** | **122** | **122** | **0** |
| Backend'de olup web'in kullanmadığı vatandaş uçları (§2) | 54 | 54 | 0 |
| 14 Ara'da gelen vatandaş uçları (yukarıda, tablolarda yok) | 13 | 13 | 0 |
| 15 Ara'da web main'e giren (yarışma 3, soru havuzu 1; sunucuda değil) | 4 | 4 | 0 |
| Mobile gerekmeyen (yönetim, sunucu→sunucu, canlıda kapalı yerel kimlik, eğitmen, site'ye özgü) | 57 | — | — |
| **Toplam yönetim dışı uç** | **250** | **193** | **0** |

**Sonuç:** Mobile gereken bütün vatandaş uçları bağlı (7 Ara: 89/102). Ayrıntı ve tarihçe `MOBIL_EKSIKLER.md`'de.

## 1. Web sitesinin kullandığı uçlar (122): 122 bağlı

### Api (Arama) — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/arama` | ✅ bağlı | live_search_service |

### Bakiye — 4/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bakiye/hareketler` | ✅ bağlı | live_coupon_service |
| POST | `/kupon/dogrula` | ✅ bağlı | live_cart_service |
| POST | `/kupon/ekle` | ✅ bağlı | live_coupon_service |
| GET | `/kuponlarim` | ✅ bağlı | live_cart_service, live_coupon_service |

### Bildirim — 7/7

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bildirimlerim` | ✅ bağlı | live_notification_service |
| POST | `/bildirimlerim/{}/okundu` | ✅ bağlı | live_notification_service |
| POST | `/ticket` | ✅ bağlı | live_support_service |
| GET | `/ticket-kategorileri` | ✅ bağlı | live_support_service |
| GET | `/ticket/{}` | ✅ bağlı | live_support_service |
| POST | `/ticket/{}/mesaj` | ✅ bağlı | live_support_service |
| GET | `/ticketlarim` | ✅ bağlı | live_support_service |

### Buan — 25/25

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/buan/gorevler/{}/izleme` | ✅ bağlı | live_buan_tasks_service (izle-kazan, 11 Ara) |
| POST | `/buan/gorevler/{}/izleme/tamamla` | ✅ bağlı | live_buan_tasks_service (izle-kazan, 11 Ara) |
| GET | `/buan/davet-baglantim` | ✅ bağlı | live_buan_tasks_service |
| GET | `/buan/gorevler` | ✅ bağlı | live_buan_service, live_buan_tasks_service, live_games_service, live_home_service |
| POST | `/buan/gorevler/{}/tamamla` | ✅ bağlı | live_buan_service, live_buan_tasks_service, live_games_service |
| GET | `/buan/gorevlerim` | ✅ bağlı | live_buan_service, live_buan_tasks_service |
| GET | `/buan/kutlamalar` | ✅ bağlı | live_buan_tasks_service |
| POST | `/buan/kutlamalar/goruldu` | ✅ bağlı | live_buan_tasks_service |
| GET | `/buan/lig` | ✅ bağlı | live_buan_service, live_home_service, live_profile_service |
| GET | `/buan/lig/cocuklar` | ✅ bağlı | live_buan_service |
| DELETE | `/buan/lig/cocuklar/{}/katilim` | ✅ bağlı | live_buan_service |
| POST | `/buan/lig/cocuklar/{}/katilim` | ✅ bağlı | live_buan_service |
| DELETE | `/buan/lig/katilim` | ✅ bağlı | live_buan_service |
| POST | `/buan/lig/katilim` | ✅ bağlı | live_buan_service |
| GET | `/buan/rozetler` | ✅ bağlı | live_buan_service, live_profile_service |
| GET | `/buan/seri` | ✅ bağlı | live_buan_service, live_home_service |
| GET | `/buan/seviye` | ✅ bağlı | live_buan_service, live_profile_service |
| GET | `/hediye-bakiyem` | ✅ bağlı | live_buan_service, live_home_service |
| GET | `/hediye-pazari` | ✅ bağlı | live_buan_service, live_home_service |
| GET | `/hediyeler` | ✅ bağlı | live_buan_service |
| GET | `/hediyeler/{}` | ✅ bağlı | live_buan_service |
| POST | `/hediyeler/{}/al` | ✅ bağlı | live_buan_service |
| GET | `/hediyelerim` | ✅ bağlı | live_buan_service |
| GET | `/puan-hareketlerim` | ✅ bağlı | live_buan_service |
| GET | `/puanlarim` | ✅ bağlı | live_buan_service, live_home_service, live_profile_service |

### Degerlendirme — 12/12

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/anket/bekleyenler` | ✅ bağlı | live_survey_service |
| GET | `/anket/{}` | ✅ bağlı | live_survey_service |
| POST | `/anket/{}/yanit` | ✅ bağlı | live_survey_service |
| GET | `/anketler/genel` | ✅ bağlı | live_survey_service |
| POST | `/anketler/genel/{}/yanit` | ✅ bağlı | live_survey_service |
| POST | `/degerlendirme` | ✅ bağlı | live_profile_service |
| POST | `/degerlendirme/{}/begen` | ✅ bağlı | live_rating_service |
| GET | `/degerlendirme/{}/{}` | ✅ bağlı | live_rating_service |
| GET | `/degerlendirme/{}/{}/hakkim` | ✅ bağlı | live_profile_service |
| GET | `/degerlendirmelerim` | ✅ bağlı | live_profile_service |
| POST | `/favori` | ✅ bağlı | live_place_service |
| GET | `/favorilerim` | ✅ bağlı | live_place_service |

### Dil — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/diller` | ✅ bağlı | live_content_service |
| POST | `/client-hatalari` | ✅ bağlı (sunucuda `uygulama: mobil` tanınınca kaydedilir) | live_crash_reporter |

### Dosya — 4/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/dosya/belgelerim` | ✅ bağlı | live_profile_service |
| POST | `/dosya/yukle` | ✅ bağlı | live_document_uploader |
| GET | `/dosya/{}` | ✅ bağlı | live_buan_tasks_service, live_consent_service |
| POST | `/dosya/{}/tamamla` | ✅ bağlı | live_document_uploader |

### Firsatlar — 10/10

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/firma/davet/bilgi` | ✅ bağlı | live_firm_service |
| POST | `/firma/davet/kabul` | ✅ bağlı | live_firm_service |
| GET | `/firma/yetkililigim` | ✅ bağlı | live_firm_service |
| GET | `/firma/{}` | ✅ bağlı | live_firm_service |
| POST | `/firma/{}/eski-kod/dogrula` | ✅ bağlı | live_firm_service |
| POST | `/firma/{}/eski-kod/kullan` | ✅ bağlı | live_firm_service |
| GET | `/firma/{}/firsatlar/{}/qr` | ✅ bağlı | live_firm_service |
| GET | `/firma/{}/kullanimlar` | ✅ bağlı | live_firm_service |
| POST | `/firsatlar/okut` | ✅ bağlı | live_opportunity_service |
| POST | `/firsatlar/{}/talep` | ✅ bağlı | live_opportunity_service |

### Icerik — 8/8

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/arama/populer` | ✅ bağlı | live_search_service |
| GET | `/icerik/anasayfa` | ✅ bağlı | live_home_service, live_support_service |
| GET | `/icerik/bannerlar` | ✅ bağlı | live_content_service |
| GET | `/icerik/kategoriler` | ✅ bağlı | live_content_service |
| GET | `/icerik/popuplar` | ✅ bağlı | live_content_service |
| GET | `/icerik/sayfa/{}` | ✅ bağlı | live_content_service, live_support_service |
| GET | `/icerik/sss` | ✅ bağlı | live_content_service, live_support_service |
| GET | `/tema` | ✅ bağlı | live_app_service: panel › Tema'daki ana / ikincil / vurgu rengi (`cssDegiskenleri`) uygulamanın tema rengine; kişinin Ayarlar'daki seçimi önceliklidir |

### Kayit — 18/18

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bekleme-teklifleri` | ✅ bağlı | live_application_service |
| GET | `/donemler` | ✅ bağlı | live_facility_service |
| GET | `/kategoriler` | ✅ bağlı | live_event_service, live_facility_service |
| GET | `/kayitlarim` | ✅ bağlı | live_application_service, live_event_service, live_profile_service |
| POST | `/kayitlarim/{}/iptal` | ✅ bağlı | live_application_service |
| GET | `/kayitlarim/{}/iptal-onizleme` | ✅ bağlı | live_application_service |
| GET | `/kayitlarim/{}/katilimlarim` | ✅ bağlı | live_application_service |
| POST | `/kayitlarim/{}/qr` | ✅ bağlı | live_application_service |
| GET | `/programlar/{}` | ✅ bağlı | live_event_service, live_facility_service |
| GET | `/programlar/{}/gruplar/uygunluk` | ✅ bağlı | live_facility_service |
| GET | `/programlar/{}/sartlar` | ✅ bağlı | live_facility_service |
| GET | `/programlar/{}/seri` | ✅ bağlı | live_facility_service |
| GET | `/programlar/{}/takvim` | ✅ bağlı | live_facility_service |
| DELETE | `/rezervasyon/kalem/{}` | ✅ bağlı | live_cart_service, live_event_service |
| GET | `/rezervasyon/on-denetim` | ✅ bağlı | live_cart_service |
| POST | `/rezervasyon/onayla` | ✅ bağlı | live_cart_service, live_event_service |
| POST | `/telafi/talep` | ✅ bağlı | live_application_service |
| GET | `/telafi/taleplerim` | ✅ bağlı | live_application_service |

### Kimlik — 22/22

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/auth/bursa-hesap/baslat` | ✅ bağlı | live_auth_service |
| POST | `/auth/bursa-hesap/callback` | ✅ bağlı | live_auth_service |
| POST | `/auth/bursa-hesap/cikis` | ✅ bağlı | live_auth_service |
| POST | `/auth/bursa-hesap/cocuklar/yenile` | ✅ bağlı | live_auth_service |
| DELETE | `/auth/bursa-hesap/cocuklar/{}` | ✅ bağlı | live_profile_service |
| GET | `/auth/bursa-hesap/islemler` | ✅ bağlı | live_profile_service |
| DELETE | `/auth/bursa-hesap/nitelik-basvurulari/{}` | ✅ bağlı | live_account_extra_service |
| DELETE | `/auth/bursa-hesap/profil/eposta/degisim` | ✅ bağlı | live_contact_change_service |
| POST | `/auth/bursa-hesap/profil/eposta/degisim` | ✅ bağlı | live_contact_change_service |
| POST | `/auth/bursa-hesap/profil/eposta/degisim/dogrula` | ✅ bağlı | live_contact_change_service |
| POST | `/auth/bursa-hesap/profil/eposta/degisim/tamamla` | ✅ bağlı | live_contact_change_service |
| DELETE | `/auth/bursa-hesap/profil/gorsel` | ✅ bağlı | live_profile_picture_service |
| GET | `/auth/bursa-hesap/profil/gorsel` | ✅ bağlı | live_profile_picture_service |
| PUT | `/auth/bursa-hesap/profil/gorsel/avatar` | ✅ bağlı | live_profile_picture_service |
| POST | `/auth/bursa-hesap/profil/gorsel/fotograf` | ✅ bağlı | live_profile_picture_service |
| POST | `/auth/bursa-hesap/profil/telefon/degisim` | ✅ bağlı | live_contact_change_service |
| POST | `/auth/bursa-hesap/profil/telefon/degisim/tamamla` | ✅ bağlı | live_contact_change_service |
| POST | `/auth/bursa-hesap/scope-reddi` | ✅ bağlı | live_auth_service |
| POST | `/auth/token-yenile` | ✅ bağlı | live_dio, token_refresher |
| GET | `/onay-metinleri` | ✅ bağlı | live_app_service |
| GET | `/onay-metinleri/odeme` | ✅ bağlı (backend PR 29; main'de değil) | live_payment_service |
| GET | `/profil` | ✅ bağlı | live_account_extra_service, live_auth_service, live_card_service, live_cart_service, live_contact_change_service, live_event_service, live_facility_service, live_profile_service |
| GET | `/profil/cocuklar` | ✅ bağlı | live_facility_service, live_profile_service |
| GET | `/profil/onaylar` | ✅ bağlı | live_consent_service |
| GET | `/profil/oturumlar` | ✅ bağlı | live_profile_service |
| POST | `/profil/oturumlar/digerlerini-kapat` | ✅ bağlı | live_profile_service |
| DELETE | `/profil/oturumlar/{}` | ✅ bağlı | live_profile_service |

### Odeme — 7/7

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/fiyat/hesapla` | ✅ bağlı | live_facility_service |
| GET | `/iade/taleplerim` | ✅ bağlı | live_application_service |
| GET | `/indirim/tanimlar` | ✅ bağlı | live_profile_service |
| GET | `/indirimlerim` | ✅ bağlı | live_cart_service, live_profile_service |
| POST | `/odeme/baslat` | ✅ bağlı | live_payment_service |
| GET | `/odeme/taksit-secenekleri` | ✅ bağlı | live_payment_service |
| GET | `/odeme/{}/durum` | ✅ bağlı | live_payment_service |

### Tesisler — 3/3

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/spor-dallari` | ✅ bağlı | live_facility_service |
| POST | `/tesis-girisi` | ✅ bağlı | live_card_service |
| GET | `/tesisler/{}` | ✅ bağlı | live_place_service, live_rating_service |

## 2. Web'in kullanmadığı vatandaş uçları (54): 54 bağlı

### Api (Arama) — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/arama/tiklama` | ✅ bağlı | live_search_service |

### Bakiye — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bakiyem` | ✅ bağlı | live_cart_service, live_coupon_service |

### Bildirim — 4/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bildirim-tercihlerim` | ✅ bağlı | live_profile_service |
| PUT | `/bildirim-tercihlerim` | ✅ bağlı | live_profile_service |
| GET | `/bildirimlerim/okunmamis-sayisi` | ✅ bağlı | live_notification_service |
| POST | `/bildirimlerim/tumunu-oku` | ✅ bağlı | live_notification_service |

### Buan — 3/3

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/buan/adim` | ✅ bağlı | live_buan_tasks_service |
| GET | `/buan/mobil-durumu` | ✅ bağlı | live_buan_service, live_buan_tasks_service |
| POST | `/buan/uygulama-girisi` | ✅ bağlı | live_buan_tasks_service |

### Degerlendirme — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/degerlendirme/{}/bildir` | ✅ bağlı | live_rating_service |

### Dosya — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/medya/{}/icerik` | ✅ bağlı | görsel adresi `LiveEndpoints.mediaUrl` |

### Firsatlar — 4/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/firsatlar` | ✅ bağlı | live_home_service, live_map_service, live_opportunity_service, live_story_service |
| GET | `/firsatlar/kategoriler` | ✅ bağlı | live_opportunity_service |
| GET | `/firsatlar/{}` | ✅ bağlı | live_map_service, live_opportunity_service |
| GET | `/firsatlarim` | ✅ bağlı | live_opportunity_service, live_profile_service |

### Icerik — 2/2

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/icerik/duyurular` | ✅ bağlı | live_content_service, live_home_service, live_story_service |
| GET | `/icerik/haberler` | ✅ bağlı | live_content_service, live_story_service |

### Kayit — 18/18

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/bekleme-teklifleri/{}/kabul` | ✅ bağlı | live_application_service |
| POST | `/bekleme-teklifleri/{}/red` | ✅ bağlı | live_application_service |
| POST | `/kartim/kod` | ✅ bağlı | live_card_service |
| GET | `/kayitlarim/kalan-hak/{}` | ✅ bağlı | live_application_service |
| GET | `/kayitlarim/{}/basvuru` | ✅ bağlı | live_application_service |
| PUT | `/kayitlarim/{}/basvuru` | ✅ bağlı | live_application_service |
| GET | `/kayitlarim/{}/onaylar` | ✅ bağlı | live_application_service |
| GET | `/programlar` | ✅ bağlı | live_event_service, live_facility_service, live_home_service, live_map_service, live_place_service, live_story_service |
| GET | `/programlar/slug/{}` | ✅ bağlı | live_event_service, live_search_service |
| GET | `/programlar/{}/dersler` | ✅ bağlı | live_catalog_service |
| GET | `/rezervasyon` | ✅ bağlı | live_cart_service, live_event_service |
| POST | `/rezervasyon` | ✅ bağlı | live_cart_service, live_event_service |
| GET | `/rezervasyon/basvuru-onerileri` | ✅ bağlı | live_facility_service |
| GET | `/rezervasyon/kalem/{}/basvuru` | ✅ bağlı | live_cart_service |
| GET | `/rezervasyon/kalem/{}/onaylar` | ✅ bağlı | live_cart_service |
| GET | `/takvim` | ✅ bağlı | live_catalog_service |
| POST | `/telafi/{}/iptal` | ✅ bağlı | live_application_service |
| GET | `/yas-gruplari` | ✅ bağlı | live_facility_service |

### Kimlik — 15/15

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/auth/bursa-hesap/cocuklar` | ✅ bağlı | live_profile_service |
| GET | `/auth/bursa-hesap/cocuklar/ekleme` | ✅ bağlı | live_profile_service |
| GET | `/auth/bursa-hesap/nitelik-basvurulari` | ✅ bağlı | live_account_extra_service |
| POST | `/auth/bursa-hesap/nitelik-basvurulari` | ✅ bağlı | live_account_extra_service |
| DELETE | `/cihazlar/token` | ✅ bağlı | live_device_service |
| POST | `/cihazlar/token` | ✅ bağlı | live_device_service |
| GET | `/karnem` | ✅ bağlı | live_account_extra_service |
| GET | `/sinav-sonuclarim` | ✅ bağlı | live_exam_result_service |
| GET | `/sinav-sonuclarim/{id}` | ✅ bağlı | live_exam_result_service |
| GET | `/sinav-sonuclarim/{id}/rapor` | ✅ bağlı | live_exam_result_service |
| PUT | `/profil` | ✅ bağlı | live_account_extra_service, live_auth_service, live_card_service, live_cart_service, live_contact_change_service, live_event_service, live_facility_service, live_profile_service |
| PUT | `/profil/dil` | ✅ bağlı | live_profile_service |
| PUT | `/profil/kart-rengi` | ✅ bağlı (sunucuda yoksa hata yazar, renk değişmez) | live_card_service |
| GET | `/profil/ilgi-alanlari` | ✅ bağlı (web main `e3899b40f`; sunucuda değil) | live_interests_service |
| PUT | `/profil/ilgi-alanlari` | ✅ bağlı (girişten sonra; web main `e3899b40f`) | live_interests_service |
| GET | `/profil/giris-baglantilari` | ✅ bağlı | live_account_extra_service |
| DELETE | `/profil/giris-baglantilari/{}` | ✅ bağlı | live_account_extra_service |
| POST | `/profil/onaylar` | ✅ bağlı | live_consent_service |

### Odeme — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/indirim/basvur` | ✅ bağlı | live_profile_service |

### Tesisler — 4/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/egitmenler/{}` | ✅ bağlı | live_catalog_service |
| GET | `/tesis-kategorileri` | ✅ bağlı | live_map_service |
| GET | `/tesisler` | ✅ bağlı | live_facility_service, live_games_service, live_home_service, live_map_service, live_place_service |
| GET | `/tesisler/{}/hizmetler` | ✅ bağlı | live_place_service |

## 3. Mobile gerekmeyen uçlar (57)

| Yöntem | Yol | Neden |
|---|---|---|
| POST | `/auth/cikis` | giriş yalnız Bursa Hesabı; çıkış `auth/bursa-hesap/cikis` |
| GET | `/auth/giris-yontemleri` | giriş yalnız Bursa Hesabı |
| POST | `/profil/cocuk` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/profil/parola` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/hesap-devir/talep` | canlıda kapalı: `[YerelVatandasKimligi]` (yalnız yerel kimlik) |
| POST | `/hesap-devir/{}/onayla` | canlıda kapalı: `[YerelVatandasKimligi]` (yalnız yerel kimlik) |
| POST | `/hesap-devir/{}/reddet` | canlıda kapalı: `[YerelVatandasKimligi]` (yalnız yerel kimlik) |
| POST | `/profil/cocuk/{}/ogrencilik-yenile` | canlıda kapalı: `[YerelVatandasKimligi]`; öğrencilik Niteliklerim'den gelir |
| POST | `/profil/ogrencilik-yenile` | canlıda kapalı: `[YerelVatandasKimligi]`; öğrencilik Niteliklerim'den gelir |
| GET | `/performans/karnem` | eğitmene özel |
| GET | `/profil/egitmen` | eğitmene özel |
| PUT | `/profil/egitmen` | eğitmene özel |
| GET | `/profil/yetkilerim` | personel yetki listesi; vatandaşta boş döner |
| POST | `/buan/davet/ziyaret` | site davet çerezi |
| GET | `/aktif-dil` | site çalışma zamanı sözlüğü; mobil metinleri uygulamada (l10n) |
| GET | `/aktif-dil/metin/{}` | site çalışma zamanı sözlüğü; mobil metinleri uygulamada (l10n) |
| GET | `/aktif-dil/sozluk` | site çalışma zamanı sözlüğü; mobil metinleri uygulamada (l10n) |
| GET | `/icerik/menu/{}` | site üst menü / alt bilgi |
| POST | `/auth/bursa-hesap/backchannel-cikis` | sunucu→sunucu |
| GET | `/odeme/callback` | sunucu→sunucu / sitenin 3D ara sayfası |
| POST | `/odeme/callback` | sunucu→sunucu / sitenin 3D ara sayfası |
| GET | `/odeme/deneme/{}/ara-sayfa` | sunucu→sunucu / sitenin 3D ara sayfası |
| GET | `/odeme/donus/{}` | sunucu→sunucu / sitenin 3D ara sayfası |
| POST | `/odeme/donus/{}` | sunucu→sunucu / sitenin 3D ara sayfası |
| POST | `/buan/gunluk-giris` | yalnız web (mobil `buan/uygulama-girisi`) |
| GET | `/captcha/client-ayari` | yalnız yerel giriş formları (canlıda kapalı) |
| GET | `/captcha/durum` | yalnız yerel giriş formları (canlıda kapalı) |
| GET | `/captcha/gorsel` | yalnız yerel giriş formları (canlıda kapalı) |
| GET | `/captcha/ayarlar` | yönetim ucu (personel yetkisi) |
| PUT | `/captcha/ayarlar` | yönetim ucu (personel yetkisi) |
| GET | `/ceviriler` | yönetim ucu (personel yetkisi) |
| PUT | `/ceviriler` | yönetim ucu (personel yetkisi) |
| GET | `/ceviriler/eksikler` | yönetim ucu (personel yetkisi) |
| DELETE | `/ceviriler/{}` | yönetim ucu (personel yetkisi) |
| POST | `/diller` | yönetim ucu (personel yetkisi) |
| PUT | `/diller/{}` | yönetim ucu (personel yetkisi) |
| PATCH | `/diller/{}/durum` | yönetim ucu (personel yetkisi) |
| POST | `/diller/{}/varsayilan-yap` | yönetim ucu (personel yetkisi) |
| GET | `/giris-yontemleri` | yönetim ucu (personel yetkisi) |
| POST | `/giris-yontemleri` | yönetim ucu (personel yetkisi) |
| PUT | `/giris-yontemleri/{}` | yönetim ucu (personel yetkisi) |
| PATCH | `/giris-yontemleri/{}/durum` | yönetim ucu (personel yetkisi) |
| GET | `/kurumlar` | yönetim ucu (personel yetkisi) |
| POST | `/kurumlar` | yönetim ucu (personel yetkisi) |
| PUT | `/kurumlar/{}` | yönetim ucu (personel yetkisi) |
| PATCH | `/kurumlar/{}/durum` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/anket` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/ciro` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/ciro/seri` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/karsilastirma` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/muhasebe-queue` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/mutabakat/{}` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/pos-ciro` | yönetim ucu (personel yetkisi) |
| GET | `/rapor/pos-kategori` | yönetim ucu (personel yetkisi) |
| GET | `/sistem-metinleri` | yönetim ucu (personel yetkisi) |
| PUT | `/sistem-metinleri` | yönetim ucu (personel yetkisi) |
| DELETE | `/sistem-metinleri/{}` | yönetim ucu (personel yetkisi) |

## 4. Backend `main`'de olmayan çağrılar

| Taraf | Yöntem | Yol | Durum |
|---|---|---|---|
| Mobil | — | `/odeme/3d/{no}`, `/odeme?deneme=` | sitenin 3D ara sayfası ve dönüş yolu (API değil, bilerek) |
