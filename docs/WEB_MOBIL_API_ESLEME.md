# Web ↔ Mobil API Eşlemesi (30 Kas 2026)

Karşılaştırılan sürümler: backend `bbb-bbbgenclikkulubu` **v0.41.5** (controller kodu), web vatandaş sitesi `panel/site`
(`api.get/post/put/del` çağrıları) ve mobil `main` (`_live.*(LiveEndpoints.*)` çağrıları). Eşleme yöntem + yol üzerinden yapıldı.
Panelin yönetim uçları (`/yonetim/**` ve personel yetkili uçlar, 347 adet) vatandaş uygulamasının kapsamı dışında, bu yüzden listede yok.

**Mobil:** ✅ bağlı (bir servis çağırıyor) · ⚠️ bağlı ama istek/yanıt eksik kullanılıyor · ◻️ `LiveEndpoints`'te tanımlı ama çağrılmıyor · ❌ mobilde hiç yok

## Özet

| Küme | Uç | Mobilde bağlı | Eksik |
|---|---|---|---|
| **Web sitesinin kullandığı vatandaş uçları** | **74** | **41** | **33** |
| Backend'de olup web'in de kullanmadığı vatandaş uçları | 37 | 2 | 35 |
| Mobile gerekmeyen (sunucu→sunucu, kapalı yerel giriş, eğitmen) | 15 | — | — |
| **Toplam vatandaş ucu** | **126** | **43** | **68** |

**Sonuç:** Web sitesinin kullandığı 74 ucun 41 tanesi mobilde bağlı. **33 tanesi eksik:** bunların 32 tanesi `LiveEndpoints`'te tanımlı ama ekranı ya da servisi yok, 1 tanesi (`medya/{id}/icerik`) mobilde hiç tanımlı değil. Bağlı görünen 41 ucun 4'ü de eksik kullanılıyor (⚠️): kayıt formu, onaylar, grup, kupon kodu ve görseller. Yani web sitesindeki uçların **tam karşılığı mobilde 37/74**.

## 1. Web sitesinin kullandığı uçlar (74): hedef bunların tamamı

Her bölümde önce eksikler, sonra bağlı olanlar sıralı.

### Kimlik ve profil — 8/14

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/auth/bursa-hesap/cocuklar/yenile` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/profil/onaylar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/profil/onaylar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/profil/oturumlar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/profil/oturumlar/digerlerini-kapat` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| DELETE | `/profil/oturumlar/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/auth/bursa-hesap/baslat` | ✅ bağlı | live_auth_service |
| POST | `/auth/bursa-hesap/callback` | ✅ bağlı | live_auth_service |
| POST | `/auth/bursa-hesap/cikis` | ✅ bağlı | live_auth_service |
| POST | `/auth/token-yenile` | ✅ bağlı | live_token_interceptor |
| GET | `/onay-metinleri` | ✅ bağlı | live_app_service |
| GET | `/profil` | ✅ bağlı | live_auth_service, live_cart_service, live_facility_service, live_profile_service |
| GET | `/profil/cocuklar` | ✅ bağlı | live_facility_service, live_profile_service |
| PUT | `/profil/dil` | ✅ bağlı | live_profile_service |

### Katalog (tesis, program, takvim) — 8/9

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/fiyat/hesapla` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/programlar` | ⚠️ bağlı, eksik | `kapakMedyaId` okunmuyor → kapak görseli boş |
| GET | `/programlar/{}` | ⚠️ bağlı, eksik | `medya` / `kapakMedyaId` okunmuyor; grup ve başvuru formu ekranda yok |
| GET | `/donemler` | ✅ bağlı | live_facility_service |
| GET | `/kategoriler` | ✅ bağlı | live_event_service, live_facility_service |
| GET | `/programlar/{}/takvim` | ✅ bağlı | live_facility_service |
| GET | `/spor-dallari` | ✅ bağlı | live_facility_service, live_home_service |
| GET | `/tesisler` | ✅ bağlı | live_facility_service, live_home_service, live_place_service, live_search_service |
| GET | `/tesisler/{}` | ✅ bağlı | live_place_service |

### Sepet, kayıt, bekleme, telafi, iade — 7/17

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/bekleme-teklifleri` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/bekleme-teklifleri/{}/kabul` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/bekleme-teklifleri/{}/red` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/iade/hesapla/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/iade/talep` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/iade/taleplerim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/kayitlarim/{}/katilimlarim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/rezervasyon/on-denetim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/telafi/talep` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/telafi/taleplerim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/rezervasyon` | ⚠️ bağlı, eksik | gövdede `grupId`, `basvuruYanitlari`, `onayKabulleri` yok (web gönderiyor) → formlu/onaylı programda 422 |
| POST | `/rezervasyon/onayla` | ⚠️ bağlı, eksik | `kuponKodu` gönderilmiyor; `beklemeyeDus` sabit `true` |
| GET | `/kayitlarim` | ✅ bağlı | live_application_service |
| POST | `/kayitlarim/{}/iptal` | ✅ bağlı | live_application_service |
| POST | `/kayitlarim/{}/qr` | ✅ bağlı | live_application_service |
| GET | `/rezervasyon` | ✅ bağlı | live_cart_service |
| DELETE | `/rezervasyon/kalem/{}` | ✅ bağlı | live_cart_service |

### Ödeme, bakiye, kupon, indirim — 7/8

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| POST | `/kupon/dogrula` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/bakiye/hareketler` | ✅ bağlı | live_coupon_service |
| GET | `/bakiyem` | ✅ bağlı | live_cart_service, live_coupon_service |
| GET | `/indirimlerim` | ✅ bağlı | live_cart_service, live_profile_service |
| POST | `/kupon/ekle` | ✅ bağlı | live_coupon_service |
| GET | `/kuponlarim` | ✅ bağlı | live_cart_service, live_coupon_service |
| POST | `/odeme/baslat` | ✅ bağlı | live_cart_service |
| GET | `/odeme/{}/durum` | ✅ bağlı | live_payment_launcher |

### Bildirim ve destek — 5/7

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/ticket/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/ticket/{}/mesaj` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/bildirim-tercihlerim` | ✅ bağlı | live_profile_service |
| PUT | `/bildirim-tercihlerim` | ✅ bağlı | live_profile_service |
| POST | `/ticket` | ✅ bağlı | live_support_service |
| GET | `/ticket-kategorileri` | ✅ bağlı | live_support_service |
| GET | `/ticketlarim` | ✅ bağlı | live_support_service |

### Anket, değerlendirme, favori — 2/10

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/anket/bekleyenler` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/anket/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/anket/{}/yanit` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/degerlendirme` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/degerlendirme/{}/begen` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/degerlendirme/{}/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/degerlendirme/{}/{}/hakkim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/degerlendirmelerim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/favori` | ✅ bağlı | live_place_service |
| GET | `/favorilerim` | ✅ bağlı | live_place_service |

### Dosya ve medya — 2/5

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/medya/{}/icerik` | ❌ yok | `LiveEndpoints`'te yok |
| GET | `/dosya/belgelerim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/dosya/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/dosya/yukle` | ✅ bağlı | live_document_uploader |
| POST | `/dosya/{}/tamamla` | ✅ bağlı | live_document_uploader |

### İçerik, dil, captcha — 2/4

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/diller` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/icerik/sayfa/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/icerik/anasayfa` | ✅ bağlı | live_home_service |
| GET | `/icerik/duyurular` | ✅ bağlı | live_home_service |

## 2. Web'in de kullanmadığı vatandaş uçları (37)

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

### Katalog (tesis, program, takvim) — 0/5

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/egitmenler/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/programlar/slug/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/programlar/{}/dersler` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/takvim` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/tesisler/{}/hizmetler` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |

### Sepet, kayıt, bekleme, telafi, iade — 0/7

| Yöntem | Yol | Mobil | Mobil kaynak / not |
|---|---|---|---|
| GET | `/kayitlarim/kalan-hak/{}` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/kayitlarim/{}/basvuru` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| PUT | `/kayitlarim/{}/basvuru` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/kayitlarim/{}/onaylar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/rezervasyon/kalem/{}/basvuru` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| GET | `/rezervasyon/kalem/{}/onaylar` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |
| POST | `/telafi/{}/iptal` | ◻️ tanımlı, çağrılmıyor | `LiveEndpoints`'te var, hiçbir servis çağırmıyor |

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

## 3. Mobile gerekmeyen uçlar (15)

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

## 4. Backend'de olmayan çağrılar

| Taraf | Yöntem | Yol | Durum |
|---|---|---|---|
| Web | GET | `/buan/market` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | GET | `/buan/tasks` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | GET | `/me/card` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | GET | `/me/card/token` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | GET | `/me/wallet` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | GET | `/opportunities` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | POST | `/buan/market/{}/redeem` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | POST | `/buan/tasks/{}/complete` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Web | POST | `/opportunities/{}/claim` | `OZELLIKLER` bayrağıyla kapalı (BUAN, fırsatlar, dijital kart) |
| Mobil | DELETE | `/cihazlar/token` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | DELETE | `/rezervasyon` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | GET | `/opportunities` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | GET | `/tesisler/yakinimda` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | POST | `/bildirimlerim/okundu` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | POST | `/bildirimlerim/{}/okundu` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
| Mobil | POST | `/cihazlar/token` | 404 alınca eski davranışa dönüyor; backend ekibinden istendi |
