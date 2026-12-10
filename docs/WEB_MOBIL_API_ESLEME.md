# Web ↔ Mobil API Eşlemesi (7 Ara 2026)

Karşılaştırılan sürümler: backend `bbb-bbbgenclikkulubu` **v0.44.0** (controller kodu), web vatandaş sitesi `panel/site`
(`api.get/post/put/del` çağrıları) ve mobil `main` (`_live.*(LiveEndpoints.*)` çağrıları). Eşleme yöntem + yol üzerinden yapıldı.
İlk sürüm 30 Kas 2026'da v0.41.5 ile çıkarıldı; BU'AN, puan, hediye ve fırsat uçları sonradan eklendi.
Panelin yönetim uçları (`/yonetim/**` ve personel yetkili uçlar, 347 adet) vatandaş uygulamasının kapsamı dışında, bu yüzden listede yok.

**Mobil:** ✅ bağlı (bir servis çağırıyor) · ⚠️ bağlı ama istek/yanıt eksik kullanılıyor · ◻️ `LiveEndpoints`'te tanımlı ama çağrılmıyor · ❌ mobilde hiç yok

## Özet

| Küme | Uç | Mobilde bağlı | Eksik |
|---|---|---|---|
| **Web sitesinin kullandığı vatandaş uçları** | **94** | **87** | **7** |
| Backend'de olup web'in de kullanmadığı vatandaş uçları | 41 | 10 | 31 |
| Mobile gerekmeyen (sunucu→sunucu, kapalı yerel giriş, eğitmen, site çerezi) | 16 | — | — |
| **Toplam vatandaş ucu** | **151** | **97** | **38** |

**Sonuç:** Web sitesinin kullandığı 94 ucun 87'si mobilde bağlı, 86'sı tam karşılıklı (30 Kas'ta 37/74). **Eksik 7 uç:**
`profil/onaylar` (GET + POST, KVKK onayları), `fiyat/hesapla`, başkalarının değerlendirmeleri (`degerlendirme/{tur}/{id}`,
`degerlendirme/{id}/begen`), belge indirme (`dosya/{id}`) ve `diller`. Kısmi kalan tek uç `programlar`: liste kartları
tasarım gereği ikonlu, kapak görseli yalnız detayda. Mobilin çağırıp backend'de olmayan 6 uç §4'te.

**10 Ara 2026 eki:** v0.44.0'dan sonra site, Bursa Hesabı işlemlerini (telefon, e-posta, çocuk, nitelik) Gençlik Kulübü
API'siyle yapmaya başladı. Bu 12 uç yukarıdaki sayımlara dahil değildir; 8'i mobilde bağlı, ayrıntı "Kimlik ve profil"
tablosunun altındaki ekte. Mobil, Bursa Hesabı'na (hesap.bursa.bel.tr) yalnız giriş ve üyelik için gider.

## 1. Web sitesinin kullandığı uçlar (94): hedef bunların tamamı

Her bölümde önce eksikler, sonra bağlı olanlar sıralı.

### Kimlik ve profil — 14/16

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/profil/onaylar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/profil/onaylar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/auth/bursa-hesap/baslat` | ✅ bağlı | live_auth_service (`mobil: true`; `mobil_kapali` → site kanalı) |
| POST | `/auth/bursa-hesap/callback` | ✅ bağlı | live_auth_service |
| POST | `/auth/bursa-hesap/cikis` | ✅ bağlı | live_auth_service |
| POST | `/auth/bursa-hesap/cocuklar` | ✅ bağlı | live_profile_service: Çocuk İşlemleri formu (veli beyanı, `Idempotency-Key`; TCKN logda maskeli, saklanmaz) |
| GET | `/auth/bursa-hesap/cocuklar/ekleme` | ❌ yok | 10 Ara: site de mobil de artık çağırmıyor; formun durumu `auth/bursa-hesap/islemler`'den okunur (aşağıdaki ek) |
| POST | `/auth/bursa-hesap/cocuklar/yenile` | ✅ bağlı | live_auth_service (çocuklar Bursa Hesabı'ndan yenilenir) |
| POST | `/auth/token-yenile` | ✅ bağlı | live_token_interceptor |
| GET | `/onay-metinleri` | ✅ bağlı | live_app_service |
| GET | `/profil` | ✅ bağlı | live_auth_service, live_cart_service, live_facility_service, live_profile_service |
| GET | `/profil/cocuklar` | ✅ bağlı | live_facility_service, live_profile_service |
| PUT | `/profil/dil` | ✅ bağlı | live_profile_service |
| GET | `/profil/oturumlar` | ✅ bağlı | live_profile_service: Profil › Aktif oturumlar |
| POST | `/profil/oturumlar/digerlerini-kapat` | ✅ bağlı | live_profile_service: Aktif oturumlar › "Diğerlerini kapat" |
| DELETE | `/profil/oturumlar/{}` | ✅ bağlı | live_profile_service: Aktif oturumlar › tek oturumu kapat |

#### Ek (10 Ara 2026): Bursa Hesabı işlemleri — 8/12

Backend `main` (9 Ara 2026, v0.44.0 sonrası) ve sitenin `servisler/hesap.ts`, `profilDegisim.ts`, `nitelik.ts`,
`kimlik.ts`, `composables/useHesapIslemleri.ts` çağrılarıyla karşılaştırıldı. Gövdeler oturumun `refreshToken`'ını taşır;
`auth/*` yolları erişim jetonunu yenilemediği için mobil önce yetkili bir GET yapar, sonra yenileme jetonunu okur.

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/auth/bursa-hesap/nitelik-basvurulari` | ❌ yok | sitede Hesabım › Niteliklerim; mobil tasarımda ekranı yok |
| POST | `/auth/bursa-hesap/nitelik-basvurulari` | ❌ yok | aynı (belgeli başvuru, multipart) |
| DELETE | `/auth/bursa-hesap/nitelik-basvurulari/{}` | ❌ yok | aynı (başvuruyu geri çekme) |
| POST | `/auth/bursa-hesap/scope-reddi` | ❌ yok | girişte merkez `invalid_scope` dönerse yeni adres; mobilde giriş hata verir, kişi yeniden dener |
| GET | `/auth/bursa-hesap/islemler` | ✅ bağlı | live_profile_service `accountOperations()`: işlem başına `acik` / `yenidenBaglan` / `yakinda` → form, uygulama içi yeniden giriş ya da "Yakında" (Çocuk İşlemleri, Ayarlar) |
| DELETE | `/auth/bursa-hesap/cocuklar/{}` | ✅ bağlı | live_profile_service `removeChild()` (`Idempotency-Key`); 409 `cocuk_kaldirma.acik_kayit_var` → açık kaydı olan çocuk kaldırılamaz |
| POST | `/auth/bursa-hesap/profil/telefon/degisim` | ✅ bağlı | live_contact_change_service: Ayarlar › Telefon; eski ve yeni numaraya kod |
| POST | `/auth/bursa-hesap/profil/telefon/degisim/tamamla` | ✅ bağlı | live_contact_change_service (iki kod, gerekiyorsa `totpKodu`) |
| POST | `/auth/bursa-hesap/profil/eposta/degisim` | ✅ bağlı | live_contact_change_service: Ayarlar › E-posta; kimlik doğrulama kodu (SMS ya da e-posta) |
| DELETE | `/auth/bursa-hesap/profil/eposta/degisim` | ✅ bağlı | live_contact_change_service: bekleyen değişikliği iptal |
| POST | `/auth/bursa-hesap/profil/eposta/degisim/tamamla` | ✅ bağlı | live_contact_change_service (kod + yeni adres) |
| POST | `/auth/bursa-hesap/profil/eposta/degisim/dogrula` | ✅ bağlı | live_contact_change_service (yeni adrese gelen kod) |

### Katalog (tesis, program, takvim) — 9/10

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/fiyat/hesapla` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/programlar` | ⚠️ bağlı, eksik | liste kartları tasarım gereği ikonlu, `kapakMedyaId` okunmuyor (kapak detayda okunuyor) |
| GET | `/donemler` | ✅ bağlı | live_facility_service |
| GET | `/kategoriler` | ✅ bağlı | live_event_service, live_facility_service |
| GET | `/programlar/{}` | ✅ bağlı | live_event_service (kapak + vitrin görseli), live_facility_service (grup, başvuru formu, onay maddeleri) |
| GET | `/programlar/{}/sartlar` | ✅ bağlı | live_facility_service `programConditions` (`cocukId` yalnız çocukta): şart kartları, beyan kutuları, "Belge yükle", ücret muafiyeti, veli kaydı |
| GET | `/programlar/{}/takvim` | ✅ bağlı | live_facility_service |
| GET | `/spor-dallari` | ✅ bağlı | live_facility_service, live_home_service |
| GET | `/tesisler` | ✅ bağlı | live_facility_service, live_home_service, live_place_service, live_search_service |
| GET | `/tesisler/{}` | ✅ bağlı | live_place_service |

### Sepet, kayıt, bekleme, telafi, iade — 17/17

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bekleme-teklifleri` | ✅ bağlı | live_application_service: yer teklifi |
| POST | `/bekleme-teklifleri/{}/kabul` | ✅ bağlı | live_application_service: yer teklifi › kabul |
| POST | `/bekleme-teklifleri/{}/red` | ✅ bağlı | live_application_service: yer teklifi › red |
| GET | `/iade/hesapla/{}` | ✅ bağlı | live_application_service: başvuru detayı › iade tutarı |
| POST | `/iade/talep` | ✅ bağlı | live_application_service: başvuru detayı › iade talebi |
| GET | `/iade/taleplerim` | ✅ bağlı | live_application_service: başvuru detayı › iade durumu |
| GET | `/kayitlarim` | ✅ bağlı | live_application_service |
| POST | `/kayitlarim/{}/iptal` | ✅ bağlı | live_application_service |
| GET | `/kayitlarim/{}/katilimlarim` | ✅ bağlı | live_application_service: başvuru detayı › yoklama |
| POST | `/kayitlarim/{}/qr` | ✅ bağlı | live_application_service |
| GET | `/rezervasyon` | ✅ bağlı | live_cart_service |
| POST | `/rezervasyon` | ✅ bağlı | live_cart_service `buildHoldBody`: `grupId`, `seansId` (SEANS), `basvuruYanitlari`, `onayKabulleri`, `beyanlar` (şartlardaki işaretli kodlar) |
| DELETE | `/rezervasyon/kalem/{}` | ✅ bağlı | live_cart_service |
| GET | `/rezervasyon/on-denetim` | ✅ bağlı | live_cart_service `precheck`: engel, uyarılar ve uygunluk `nedenler`i (eksik belgede "Belge yükle") |
| POST | `/rezervasyon/onayla` | ✅ bağlı | live_cart_service (`kuponKodu`; `beklemeyeDus` yalnız kullanıcı onayıyla) |
| POST | `/telafi/talep` | ✅ bağlı | live_application_service: başvuru detayı › telafi talebi |
| GET | `/telafi/taleplerim` | ✅ bağlı | live_application_service: başvuru detayı › telafi talepleri |

### Ödeme, bakiye, kupon, indirim — 10/10

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bakiye/hareketler` | ✅ bağlı | live_coupon_service |
| GET | `/bakiyem` | ✅ bağlı | live_cart_service, live_coupon_service |
| GET | `/indirim/tanimlar` | ✅ bağlı | live_profile_service: başvurulabilir indirim türleri |
| GET | `/indirimlerim` | ✅ bağlı | live_cart_service, live_profile_service |
| POST | `/kupon/dogrula` | ✅ bağlı | live_cart_service: Satın al ekranında kupon kodu |
| POST | `/kupon/ekle` | ✅ bağlı | live_coupon_service |
| GET | `/kuponlarim` | ✅ bağlı | live_cart_service, live_coupon_service |
| POST | `/odeme/baslat` | ✅ bağlı | live_payment_service (kartlı; ücretsize düşen kayıt kartsız) |
| GET | `/odeme/taksit-secenekleri` | ✅ bağlı | live_payment_service (yalnız hizmet bedeli; taksit kullanılmaz) |
| GET | `/odeme/{}/durum` | ✅ bağlı | live_payment_service |

### Bildirim ve destek — 7/7

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bildirim-tercihlerim` | ✅ bağlı | live_profile_service |
| PUT | `/bildirim-tercihlerim` | ✅ bağlı | live_profile_service |
| POST | `/ticket` | ✅ bağlı | live_support_service |
| GET | `/ticket-kategorileri` | ✅ bağlı | live_support_service |
| GET | `/ticket/{}` | ✅ bağlı | live_support_service: destek yazışması |
| POST | `/ticket/{}/mesaj` | ✅ bağlı | live_support_service: destek yazışması › yanıt |
| GET | `/ticketlarim` | ✅ bağlı | live_support_service |

### Anket, değerlendirme, favori — 8/10

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/degerlendirme/{}/begen` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/degerlendirme/{}/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/anket/bekleyenler` | ✅ bağlı | live_survey_service, live_profile_service |
| GET | `/anket/{}` | ✅ bağlı | live_survey_service |
| POST | `/anket/{}/yanit` | ✅ bağlı | live_survey_service |
| POST | `/degerlendirme` | ✅ bağlı | live_profile_service: değerlendirme formu |
| GET | `/degerlendirme/{}/{}/hakkim` | ✅ bağlı | live_profile_service: değerlendirme hakkı |
| GET | `/degerlendirmelerim` | ✅ bağlı | live_profile_service: Profil › Değerlendirmelerim |
| POST | `/favori` | ✅ bağlı | live_place_service |
| GET | `/favorilerim` | ✅ bağlı | live_place_service |

### Dosya ve medya — 4/5

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/dosya/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/dosya/belgelerim` | ✅ bağlı | live_profile_service: Belgelerim |
| POST | `/dosya/yukle` | ✅ bağlı | live_document_uploader |
| POST | `/dosya/{}/tamamla` | ✅ bağlı | live_document_uploader |
| GET | `/medya/{}/icerik` | ✅ bağlı | görsel adresi `LiveEndpoints.mediaUrl`: program kapağı, tesis galerisi, içerik görselleri |

### İçerik, dil, captcha — 3/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/diller` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/icerik/anasayfa` | ✅ bağlı | live_home_service |
| GET | `/icerik/duyurular` | ✅ bağlı | live_home_service |
| GET | `/icerik/sayfa/{}` | ✅ bağlı | live_support_service: içerik sayfaları |

### BU'AN, puan ve hediye — 12/12

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/buan/davet-baglantim` | ✅ bağlı | live_buan_tasks_service: "Arkadaşını davet et" |
| GET | `/buan/gorevler` | ✅ bağlı | live_buan_service (otomatik görev, görsel, tavanlar) |
| POST | `/buan/gorevler/{}/tamamla` | ✅ bağlı | live_buan_service |
| GET | `/buan/gorevlerim` | ✅ bağlı | live_buan_service: görev geçmişi |
| GET | `/hediye-bakiyem` | ✅ bağlı | live_buan_service |
| GET | `/hediye-pazari` | ✅ bağlı | live_buan_service: pazar açık mı (`GiftMarketFlag`) |
| GET | `/hediyeler` | ✅ bağlı | live_buan_service |
| GET | `/hediyeler/{}` | ✅ bağlı | live_buan_service |
| POST | `/hediyeler/{}/al` | ✅ bağlı | live_buan_service (`Idempotency-Key`; adres logda maskeli) |
| GET | `/hediyelerim` | ✅ bağlı | live_buan_service: BU'AN › Hediyelerim |
| GET | `/puanlarim` | ✅ bağlı | live_buan_service: Profil › Puanlarım |
| POST | `/tesis-girisi` | ✅ bağlı | live_card_service: merkez QR'ı + konum |

### Fırsatlar — 5/5

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/firsatlar` | ✅ bağlı | live_opportunity_service, live_home_service |
| GET | `/firsatlar/kategoriler` | ✅ bağlı | live_opportunity_service |
| GET | `/firsatlar/{}` | ✅ bağlı | live_opportunity_service |
| POST | `/firsatlar/{}/talep` | ✅ bağlı | live_opportunity_service (`Idempotency-Key`) |
| GET | `/firsatlarim` | ✅ bağlı | live_opportunity_service |

## 2. Web'in de kullanmadığı vatandaş uçları (41)

Backend'de var, web sitesi henüz kullanmıyor. Mobilde gerekip gerekmediğine ayrıca karar verilmeli.

### Kimlik ve profil — 0/12

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/hesap-devir/talep` | ❌ yok | `LiveEndpoints`'te yok |
| POST | `/hesap-devir/{}/onayla` | ❌ yok | `LiveEndpoints`'te yok |
| POST | `/hesap-devir/{}/reddet` | ❌ yok | `LiveEndpoints`'te yok |
| POST | `/profil/cocuk/{}/ogrencilik-yenile` | ❌ yok | `LiveEndpoints`'te yok |
| DELETE | `/profil/giris-baglantilari/{}` | ❌ yok | `LiveEndpoints`'te yok |
| POST | `/profil/ogrencilik-yenile` | ❌ yok | `LiveEndpoints`'te yok |
| POST | `/auth/cikis` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/auth/giris-yontemleri` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/karnem` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| PUT | `/profil` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/profil/giris-baglantilari` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/profil/yetkilerim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |

### Katalog (tesis, program, takvim) — 1/5

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/egitmenler/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/programlar/{}/dersler` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/takvim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/tesisler/{}/hizmetler` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/programlar/slug/{}` | ✅ bağlı | live_event_service: slug ile açılan bağlantı |

### Sepet, kayıt, bekleme, telafi, iade — 3/7

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/kayitlarim/{}/basvuru` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| PUT | `/kayitlarim/{}/basvuru` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/rezervasyon/kalem/{}/basvuru` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/rezervasyon/kalem/{}/onaylar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/kayitlarim/kalan-hak/{}` | ✅ bağlı | live_application_service: başvuru detayı › kalan hak |
| GET | `/kayitlarim/{}/onaylar` | ✅ bağlı | live_application_service: başvuru detayı › onaylar |
| POST | `/telafi/{}/iptal` | ✅ bağlı | live_application_service: telafi talebini geri çek |

### Ödeme, bakiye, kupon, indirim — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/indirim/basvur` | ✅ bağlı | live_profile_service |

### Bildirim ve destek — 1/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bildirimlerim` | ✅ bağlı | live_notification_service |

### Anket, değerlendirme, favori — 0/1

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/degerlendirme/{}/bildir` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |

### İçerik, dil, captcha — 0/10

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/captcha/durum` | ❌ yok | `LiveEndpoints`'te yok |
| GET | `/captcha/gorsel` | ❌ yok | `LiveEndpoints`'te yok |
| GET | `/aktif-dil` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/aktif-dil/metin/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/aktif-dil/sozluk` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/captcha/client-ayari` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/icerik/haberler` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/icerik/kategoriler` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/icerik/menu/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/tema` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |

### BU'AN mobil ve dijital kart — 4/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/buan/adim` | ✅ bağlı | live_buan_tasks_service: HealthKit / Health Connect adımları |
| GET | `/buan/mobil-durumu` | ✅ bağlı | live_buan_tasks_service: mobil uçlar açık mı |
| POST | `/buan/uygulama-girisi` | ✅ bağlı | live_buan_tasks_service: günlük uygulama girişi |
| POST | `/kartim/kod` | ✅ bağlı | live_card_service: dijital kart kodu |

## 3. Mobile gerekmeyen uçlar (16)

| Yöntem | Yol | Neden |
|---|---|---|
| POST | `/auth/bursa-hesap/backchannel-cikis` | sunucu→sunucu |
| POST | `/auth/giris` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/auth/kayit` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/auth/otp-dogrula` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/auth/otp-gonder` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/auth/{}/baslat` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/auth/{}/callback` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/odeme/callback` | sunucu→sunucu |
| GET | `/odeme/callback` | sunucu→sunucu |
| GET | `/performans/karnem` | eğitmene özel |
| POST | `/profil/cocuk` | canlıda kapalı (yalnız Bursa Hesabı) |
| GET | `/profil/egitmen` | eğitmene özel |
| PUT | `/profil/egitmen` | eğitmene özel |
| POST | `/profil/parola` | canlıda kapalı (yalnız Bursa Hesabı) |
| POST | `/webhook/iletim` | sunucu→sunucu |
| POST | `/buan/davet/ziyaret` | site davet çerezi (mobil davet bağlantısı siteyi açar) |

## 4. Backend'de olmayan çağrılar

| Taraf | Yöntem | Yol | Durum |
|---|---|---|---|
| Web | GET | `/me/card` | `OZELLIKLER` bayrağıyla kapalı (dijital kart) |
| Web | GET | `/me/card/token` | `OZELLIKLER` bayrağıyla kapalı (dijital kart) |
| Mobil | DELETE | `/cihazlar/token` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | DELETE | `/rezervasyon` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | GET | `/tesisler/yakinimda` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | POST | `/bildirimlerim/okundu` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | POST | `/bildirimlerim/{}/okundu` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | POST | `/cihazlar/token` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
