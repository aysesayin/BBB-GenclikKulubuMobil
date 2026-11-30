# Web Uygulaması API Listesi — genclik.bursa.bel.tr

Kaynak: `bbb-bbbgenclikkulubu` deposu, `origin/main` = **v0.32.2** (26 Kas 2026), controller kodundan otomatik çıkarıldı.
Taban adres: `https://genclik.bursa.bel.tr` — tüm uçlar `/api/v1` altında; zarf yok, hatalar RFC 9457 ProblemDetails.

**Toplam 456 uç:** vatandaş / herkese açık **126** (herkese açık 45, giriş gerekli 81), yönetim paneli / personel **330**.

**Erişim:** *Herkese açık* = token gerekmez; *Giriş gerekli* = `Authorization: Bearer` (vatandaş ya da personel);
*Yetki: X* = personel politikası (`Politikalar.X`). **Mobil:** ✅ mobil uygulama canlı modda bu ucu çağırıyor;
◻️ `LiveEndpoints`'te tanımlı ama henüz çağrılmıyor; boş = mobilde yok.

> Canlıda `Kimlik:YalnizMerkeziGiris=true`: yerel giriş/kayıt uçları (`auth/kayit`, `auth/otp-gonder`, `auth/otp-dogrula`,
> `auth/giris`, `profil/cocuk`, `profil/parola`) kodda var ama **404** döner; vatandaş girişi yalnız Bursa Hesabı (OIDC).
> `odeme/callback` ve `webhook/iletim` sanal POS / SMS sağlayıcısının sunucudan çağırdığı uçlardır.

Mobil kullanım: 41 uç çağrılıyor, 61 uç tanımlı ama kullanılmıyor.

## İçindekiler

1. [Vatandaş ve herkese açık uçlar](#vatandaş-ve-herkese-açık-uçlar)
2. [Yönetim paneli ve personel uçları](#yönetim-paneli-ve-personel-uçları)
3. [Mobilde tanımlı ama backend'de olmayan uçlar](#mobilde-tanımlı-ama-backendde-olmayan-uçlar)

## Vatandaş ve herkese açık uçlar

### Kimlik ve profil (35)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| POST | `/api/v1/auth/bursa-hesap/backchannel-cikis` | Herkese açık |  | OIDC Back-Channel Logout: merkez, vatandaş orada (ya da başka bir belediye uygulamasında) çıkış yapınca signed logout_token'ı form olarak POST eder. Kimlik … |
| POST | `/api/v1/auth/bursa-hesap/baslat` | Herkese açık | ✅ | Merkeze yönlendirme adresini üretir (state + nonce + PKCE sunucuda saklanır). |
| POST | `/api/v1/auth/bursa-hesap/callback` | Herkese açık | ✅ | Merkezden dönüş: kod takası, kişi eşleme, çocuk eşitleme, oturum. |
| POST | `/api/v1/auth/bursa-hesap/cikis` | Giriş gerekli | ✅ |  |
| POST | `/api/v1/auth/bursa-hesap/cocuklar/yenile` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/auth/cikis` | Giriş gerekli | ◻️ | Oturumu kapatır. Kendi oturumunuz dışındaki oturumları kapatamazsınız. |
| POST | `/api/v1/auth/giris` | Herkese açık |  | Telefon + parola ile giriş. Telefonu doğrulanmamış hesap giremez. |
| GET | `/api/v1/auth/giris-yontemleri` | Herkese açık | ◻️ |  |
| POST | `/api/v1/auth/kayit` | Herkese açık |  |  |
| POST | `/api/v1/auth/otp-dogrula` | Herkese açık |  | OTP kodunu doğrular ve oturum açar. Kod tek kullanımlıktır. İlk başarılı doğrulamada telefon doğrulanmış olarak işaretlenir. |
| POST | `/api/v1/auth/otp-gonder` | Herkese açık |  |  |
| POST | `/api/v1/auth/token-yenile` | Herkese açık | ✅ |  |
| POST | `/api/v1/auth/{tip}/baslat` | Herkese açık |  |  |
| POST | `/api/v1/auth/{tip}/callback` | Herkese açık |  | Dış provider'dan dönüşü işler ve oturum açar. Eşleşme modu BAGLAMA olan yöntemde eşleşen bir hesap bulunursa oturum açılmaz: yanıtta baglamaGerekli=true döner … |
| POST | `/api/v1/hesap-devir/talep` | Giriş gerekli |  |  |
| POST | `/api/v1/hesap-devir/{talepId}/onayla` | Giriş gerekli |  | Doğrulama koduyla devri tamamlar. |
| POST | `/api/v1/hesap-devir/{talepId}/reddet` | Giriş gerekli |  |  |
| GET | `/api/v1/karnem` | Giriş gerekli | ◻️ | Oturumdaki vatandaşın puanı, gecikmesi ve hareket geçmişi. |
| GET | `/api/v1/onay-metinleri` | Herkese açık | ◻️ |  |
| GET | `/api/v1/profil` | Giriş gerekli | ✅ | Giriş yapmış vatandaşın profili. TC/telefon maskeli döner. |
| PUT | `/api/v1/profil` | Giriş gerekli | ✅ |  |
| POST | `/api/v1/profil/cocuk` | Giriş gerekli |  | Çocuk profili ekler. Çocuk 18 yaşından küçük olmalıdır. |
| POST | `/api/v1/profil/cocuk/{cocukId}/ogrencilik-yenile` | Giriş gerekli |  | Çocuğun öğrencilik niteliğini KPS'den yeniler. Yalnız kendi çocuğu (yoksa 404). |
| GET | `/api/v1/profil/cocuklar` | Giriş gerekli | ✅ | Vatandaşın çocuk profilleri. |
| PUT | `/api/v1/profil/dil` | Giriş gerekli | ✅ |  |
| GET | `/api/v1/profil/giris-baglantilari` | Giriş gerekli | ◻️ | Vatandaşın bağlı dış hesaplarını listeler. Görünen ad maskeli döner ("ib****@example.com"). |
| DELETE | `/api/v1/profil/giris-baglantilari/{baglantiId}` | Giriş gerekli |  |  |
| POST | `/api/v1/profil/ogrencilik-yenile` | Giriş gerekli |  |  |
| GET | `/api/v1/profil/onaylar` | Giriş gerekli | ◻️ | Tip başına güncel metin ve vatandaşın durumu. |
| POST | `/api/v1/profil/onaylar` | Giriş gerekli | ◻️ | Seçilen güncel metinleri onaylar (idempotent). |
| GET | `/api/v1/profil/oturumlar` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/profil/oturumlar/digerlerini-kapat` | Giriş gerekli | ◻️ |  |
| DELETE | `/api/v1/profil/oturumlar/{oturumId}` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/profil/parola` | Giriş gerekli |  |  |
| GET | `/api/v1/profil/yetkilerim` | Giriş gerekli | ◻️ |  |

### Program, rezervasyon, kayıt (29)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/bekleme-teklifleri` | Giriş gerekli | ◻️ | Yanıt bekleyen yer teklifleri — program adı ve son yanıt anıyla. |
| POST | `/api/v1/bekleme-teklifleri/{teklifId}/kabul` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/bekleme-teklifleri/{teklifId}/red` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/donemler` | Herkese açık | ✅ | Aktif dönemler — program filtresinde kullanılır. |
| GET | `/api/v1/kategoriler` | Herkese açık | ✅ | Aktif kategoriler — kurumId içermez. |
| GET | `/api/v1/kayitlarim` | Giriş gerekli | ✅ | Kendi ve çocuklarının kayıtları (iptal edilenler dahil). |
| GET | `/api/v1/kayitlarim/kalan-hak/{programId}` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/kayitlarim/{kayitId}/basvuru` | Giriş gerekli | ◻️ | Kaydın başvuru yanıtları — vatandaşın kendi verisi (uyarlama Aşama 12, KVKK m.11). Sağlık notu da döner: yetki ayrımı personel içindir. |
| PUT | `/api/v1/kayitlarim/{kayitId}/basvuru` | Giriş gerekli | ◻️ | Başvuru yanıtlarını düzeltir — program başlayana kadar, yalnızca sonuçlanmamış kayıtta. Gövde yanıtların TAMAMIDIR (tam-replace): gönderilmeyen isteğe bağlı … |
| POST | `/api/v1/kayitlarim/{kayitId}/iptal` | Giriş gerekli | ✅ |  |
| GET | `/api/v1/kayitlarim/{kayitId}/katilimlarim` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/kayitlarim/{kayitId}/onaylar` | Giriş gerekli | ◻️ | Kaydın program onay kabulleri — onaylanan metnin kopyası, hash'i, an ve IP (uyarlama Aşama 12). Başkasının kaydında boş liste döner. |
| POST | `/api/v1/kayitlarim/{kayitId}/qr` | Giriş gerekli | ✅ |  |
| GET | `/api/v1/programlar` | Herkese açık | ✅ | Yayındaki programları sayfalı listeler. Dönem, kategori, tesis, branş ve ada göre filtrelenebilir. |
| GET | `/api/v1/programlar/slug/{slug}` | Herkese açık | ◻️ | Programı ön yüz adresiyle (slug) getirir (uyarlama Aşama 4). |
| GET | `/api/v1/programlar/{id}` | Herkese açık | ✅ |  |
| GET | `/api/v1/programlar/{id}/dersler` | Herkese açık | ◻️ | Programın ders takvimi. |
| GET | `/api/v1/programlar/{programId}/takvim` | Herkese açık | ✅ |  |
| GET | `/api/v1/rezervasyon` | Giriş gerekli | ✅ | Açık rezervasyon — kalemler, tutar ve kalan süre. Rezervasyon yoksa boş bir görünüm döner (404 DEĞİL): "henüz yer tutmadın" bir hata değil, geçerli bir … |
| POST | `/api/v1/rezervasyon` | Giriş gerekli | ✅ |  |
| DELETE | `/api/v1/rezervasyon/kalem/{kalemId}` | Giriş gerekli | ✅ | Rezervasyondan vazgeçer — tutulan yeri hemen serbest bırakır. Süre dolmasını beklemeye gerek yok: vazgeçen kullanıcının yeri bekleme listesindekilere anında … |
| GET | `/api/v1/rezervasyon/kalem/{kalemId}/basvuru` | Giriş gerekli | ◻️ | Kalemle gönderilen başvuru yanıtları (uyarlama Aşama 12) — onay ekranı ödemeden önce "ne gönderdim" sorusunu yanıtlar. |
| GET | `/api/v1/rezervasyon/kalem/{kalemId}/onaylar` | Giriş gerekli | ◻️ | Kalemde kabul edilen program onay metinleri (uyarlama Aşama 12). Başkasının kaleminde boş liste döner. |
| GET | `/api/v1/rezervasyon/on-denetim` | Giriş gerekli | ◻️ | Kayıttan ÖNCE ön denetim: bu katılımcı için engel (zaten kayıtlı, ödeme bekliyor, bekleme listesinde, saat çakışması — 409 kodlarıyla aynı) ve uyarılar (yakın … |
| POST | `/api/v1/rezervasyon/onayla` | Giriş gerekli | ✅ |  |
| GET | `/api/v1/takvim` | Herkese açık | ◻️ |  |
| POST | `/api/v1/telafi/talep` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/telafi/taleplerim` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/telafi/{talepId}/iptal` | Giriş gerekli | ◻️ | Kendi telafi talebini iptal eder. Seansa yerleşmişse kontenjan geri açılır. |

### Ödeme, fiyat, iade, indirim (10)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| POST | `/api/v1/fiyat/hesapla` | Herkese açık | ◻️ | Program için seçilen eksen değerlerine göre fiyatı hesaplar. |
| GET | `/api/v1/iade/hesapla/{kayitId}` | Giriş gerekli | ◻️ | İade tutarını hesaplar — talep açmadan önce. Vatandaş "ne kadar geri alacağım" sorusunu talep açmadan yanıtlayabilmelidir. |
| POST | `/api/v1/iade/talep` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/iade/taleplerim` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/indirim/basvur` | Giriş gerekli | ✅ |  |
| GET | `/api/v1/indirimlerim` | Giriş gerekli | ✅ | Vatandaşın indirim hakları ve başvuru durumları. kullanilabilirMi, onaylı olmanın yanı sıra belge geçerlilik penceresinin de tuttuğunu gösterir. |
| POST | `/api/v1/odeme/baslat` | Giriş gerekli | ✅ |  |
| GET | `/api/v1/odeme/callback` | Herkese açık |  |  |
| POST | `/api/v1/odeme/callback` | Herkese açık |  |  |
| GET | `/api/v1/odeme/{odemeId}/durum` | Giriş gerekli | ✅ | Ödemenin güncel durumu. Client, kullanıcı POS'tan döndüğünde sonucu buradan yoklar — callback'in işlenmesi bir an gecikebilir. |

### Bakiye ve kupon (5)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/bakiye/hareketler` | Giriş gerekli | ✅ | Bakiye hareketleri (sayfalı, en yeni önce). |
| GET | `/api/v1/bakiyem` | Giriş gerekli | ✅ | Güncel bakiye. |
| POST | `/api/v1/kupon/dogrula` | Giriş gerekli | ◻️ | Kuponu kullanmadan sınar — checkout öncesi indirim önizlemesi. |
| POST | `/api/v1/kupon/ekle` | Giriş gerekli | ✅ | Kodla kupon ekler. |
| GET | `/api/v1/kuponlarim` | Giriş gerekli | ✅ | Kullanılabilir kuponlar (atanan + kodla eklenen). |

### Bildirim ve destek (ticket) (9)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/bildirim-tercihlerim` | Giriş gerekli | ✅ | Bildirim tercihleri. |
| PUT | `/api/v1/bildirim-tercihlerim` | Giriş gerekli | ✅ | Tercihleri günceller. |
| GET | `/api/v1/bildirimlerim` | Giriş gerekli | ✅ | Vatandaşın bildirim geçmişi. |
| POST | `/api/v1/ticket` | Giriş gerekli | ✅ | Ticket açar. |
| GET | `/api/v1/ticket-kategorileri` | Giriş gerekli | ✅ | Açık ticket kategorileri. |
| GET | `/api/v1/ticket/{ticketId}` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/ticket/{ticketId}/mesaj` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/ticketlarim` | Giriş gerekli | ✅ | Vatandaşın ticket'ları. |
| POST | `/api/v1/webhook/iletim` | Herkese açık |  | Teslim raporunu işler. |

### Değerlendirme, anket, favori (12)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/anket/bekleyenler` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/anket/{gonderimId}` | Giriş gerekli | ◻️ | Anket formunu getirir — sorularıyla birlikte. |
| POST | `/api/v1/anket/{gonderimId}/yanit` | Giriş gerekli | ◻️ | Anketi yanıtlar. Zorunlu soruların tamamı yanıtlanmalıdır: yarım anket, rapor ortalamalarını yanıltıcı biçimde etkilerdi. |
| POST | `/api/v1/degerlendirme` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/degerlendirme/{degerlendirmeId}/begen` | Giriş gerekli | ◻️ |  |
| POST | `/api/v1/degerlendirme/{degerlendirmeId}/bildir` | Giriş gerekli | ◻️ | Uygunsuz yorumu moderasyona bildirir. Yorum yayından hemen kaldırılmaz: tek şikâyetle gizlemek, kötü niyetli bir kullanıcının olumsuz yorumları susturmasına … |
| GET | `/api/v1/degerlendirme/{hedefTipi}/{hedefId}` | Herkese açık | ◻️ | Hedefin değerlendirmeleri — herkese açık. Anonim yorumlarda vatandaş kimliği yanıta konmaz. |
| GET | `/api/v1/degerlendirme/{hedefTipi}/{hedefId}/hakkim` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/degerlendirmelerim` | Giriş gerekli | ◻️ | Vatandaşın kendi değerlendirmeleri. |
| POST | `/api/v1/favori` | Giriş gerekli | ◻️ |  |
| GET | `/api/v1/favorilerim` | Giriş gerekli | ◻️ | Vatandaşın favorileri. |
| GET | `/api/v1/performans/karnem` | Giriş gerekli |  | Oturumdaki eğitmenin karneleri. |

### Tesis, spor dalı, eğitmen (7)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/egitmenler/{id}` | Herkese açık | ◻️ | Public eğitmen profili. |
| GET | `/api/v1/profil/egitmen` | Giriş gerekli |  | Oturumdaki eğitmenin kendi profili. |
| PUT | `/api/v1/profil/egitmen` | Giriş gerekli |  | Kendi profilini günceller. |
| GET | `/api/v1/spor-dallari` | Herkese açık | ✅ | Aktif branşlar — tesis filtresinde kullanılır. |
| GET | `/api/v1/tesisler` | Herkese açık | ✅ | Aktif tesisleri sayfalı listeler. Branşa ve ada göre filtrelenebilir. |
| GET | `/api/v1/tesisler/{id}/hizmetler` | Herkese açık | ◻️ | Bir tesisin aktif hizmet ağacı. |
| GET | `/api/v1/tesisler/{slug}` | Herkese açık | ✅ |  |

### İçerik (CMS) (7)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/icerik/anasayfa` | Herkese açık | ✅ | Anasayfa blokları (canlı veriyle). |
| GET | `/api/v1/icerik/duyurular` | Herkese açık | ✅ | Duyurular. |
| GET | `/api/v1/icerik/haberler` | Herkese açık | ◻️ | Haberler. |
| GET | `/api/v1/icerik/kategoriler` | Herkese açık | ◻️ |  |
| GET | `/api/v1/icerik/menu/{konum}` | Herkese açık | ◻️ | Menü ağacı. |
| GET | `/api/v1/icerik/sayfa/{slug}` | Herkese açık | ◻️ | Slug ile sayfa detayı. |
| GET | `/api/v1/tema` | Herkese açık | ◻️ | Çözümlenmiş tema. |

### Dosya ve medya (5)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/dosya/belgelerim` | Giriş gerekli | ◻️ | Vatandaşın belgeleri. |
| POST | `/api/v1/dosya/yukle` | Giriş gerekli | ✅ |  |
| GET | `/api/v1/dosya/{belgeId}` | Giriş gerekli | ◻️ | İndirme için signed URL döner. |
| POST | `/api/v1/dosya/{belgeId}/tamamla` | Giriş gerekli | ✅ | Yüklemeyi tamamlar: içerik doğrulanır, tarama queue'suna alınır. |
| GET | `/api/v1/medya/{id}/icerik` | Herkese açık |  |  |

### Dil ve çeviri (4)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/aktif-dil` | Herkese açık | ◻️ | Bu istek için çözülen dili döndürür. Çözümleme sırası: profil dili → Accept-Language → varsayılan dil. |
| GET | `/api/v1/aktif-dil/metin/{anahtar}` | Herkese açık | ◻️ | Bir sistem metnini aktif dilde döndürür — yerelleştirme ve fallback davranışını doğrulamak için. İstenen dilde metin yoksa varsayılan dile düşülür. |
| GET | `/api/v1/aktif-dil/sozluk` | Herkese açık | ◻️ |  |
| GET | `/api/v1/diller` | Herkese açık | ◻️ |  |

### Güvenlik (captcha) (1)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/api/v1/captcha/client-ayari` | Herkese açık | ◻️ |  |

### Sistem (2)

| Yöntem | Yol | Erişim | Mobil | Açıklama |
|---|---|---|---|---|
| GET | `/health` | Herkese açık |  | Canlılık denetimi. |
| GET | `/health/ready` | Herkese açık |  | Hazırlık denetimi (veritabanı vb.). |

## Yönetim paneli ve personel uçları

Yönetim paneli (`/yonetim/`) ve personel yetkisi isteyen uçlar. Mobil uygulama bunları kullanmaz.

### Kimlik ve profil — yönetim (58)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| POST | `/api/v1/auth/yonetim/giris` | Herkese açık | Yönetim paneli girişi (admin, eğitmen, rapor görüntüleyici). |
| GET | `/api/v1/giris-yontemleri` | Yetki: GirisYontemiYonet | Tüm tanımları listeler (pasifler dahil). |
| POST | `/api/v1/giris-yontemleri` | Yetki: GirisYontemiYonet |  |
| PUT | `/api/v1/giris-yontemleri/{id}` | Yetki: GirisYontemiYonet | Tanımı günceller. ayarlar gönderilmezse mevcut secret'lar korunur. |
| PATCH | `/api/v1/giris-yontemleri/{id}/durum` | Yetki: GirisYontemiYonet | Yöntemi açar veya kapatır. SMS ile giriş kapatılamaz — kapatılırsa sisteme kimse giremez. |
| GET | `/api/v1/yonetim/kara-liste` | Yetki: SistemYonet | Aktif engeller. |
| POST | `/api/v1/yonetim/kara-liste` | Yetki: SistemYonet | Elle engel ekler. |
| GET | `/api/v1/yonetim/kara-liste-ayarlari` | Yetki: SistemYonet | Güncel eşikler. |
| PUT | `/api/v1/yonetim/kara-liste-ayarlari` | Yetki: SistemYonet | Eşikleri günceller. |
| POST | `/api/v1/yonetim/kara-liste/degerlendir` | Yetki: SistemYonet | Otomatik değerlendirmeyi elle tetikler. |
| GET | `/api/v1/yonetim/kara-liste/oneriler` | Yetki: SistemYonet | Personel değerlendirme ortalaması eşik altında kalan, aktif engeli olmayan katılımcılar. Öneridir — engel otomatik konmaz. |
| GET | `/api/v1/yonetim/kara-liste/vatandas/{vatandasId}` | Yetki: SistemYonet | Bir vatandaşın engel geçmişi. |
| DELETE | `/api/v1/yonetim/kara-liste/{engelId}` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/karne/{vatandasId}` | Yetki: SistemYonet | Bir vatandaşın karnesi. |
| POST | `/api/v1/yonetim/karne/{vatandasId}/duzeltme` | Yetki: SistemYonet | Elle puan düzeltmesi. |
| POST | `/api/v1/yonetim/katilimci-degerlendirmeleri` | Yetki: YoklamaAlabilir |  |
| GET | `/api/v1/yonetim/katilimci-degerlendirmeleri/program/{programId}` | Yetki: YoklamaAlabilir | Programın kayıtlarına yazılmış değerlendirmeler. |
| GET | `/api/v1/yonetim/katilimci-degerlendirmeleri/vatandas/{vatandasId}` | Yetki: YoklamaAlabilir | Vatandaşın scope'taki değerlendirmeleri + ortalama. Okuma denetim izine yazılır. |
| POST | `/api/v1/yonetim/kimlik-dogrulama/endpointler` | Yetki: KimlikDogrulamaYonet |  |
| GET | `/api/v1/yonetim/kimlik-dogrulama/providerlar` | Yetki: KimlikDogrulamaYonet | Tüm provider'lar ve endpoint'leri — secret'lar hariç. |
| POST | `/api/v1/yonetim/kimlik-dogrulama/providerlar` | Yetki: KimlikDogrulamaYonet |  |
| PUT | `/api/v1/yonetim/kimlik-dogrulama/providerlar/{id}` | Yetki: KimlikDogrulamaYonet | Provider'ı günceller. Tip ve kod DEĞİŞTİRİLEMEZ — loglar bunlara başvurur. ayarlar gönderilmezse mevcut secret'lar korunur. |
| PATCH | `/api/v1/yonetim/kimlik-dogrulama/providerlar/{id}/durum` | Yetki: KimlikDogrulamaYonet | Provider'ı açar veya kapatır. |
| GET | `/api/v1/yonetim/onay-metinleri` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/onay-metinleri` | Yetki: SistemYonet | Yeni sürüm taslağı. Sürüm numarasını sunucu verir. |
| PUT | `/api/v1/yonetim/onay-metinleri/{metinId}` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/onay-metinleri/{metinId}/yayinla` | Yetki: SistemYonet | Taslağı yürürlüğe koyar. Geri alınamaz ve tüm vatandaşlar yeni sürümü onaylayana kadar kurs kaydı yapamaz. |
| GET | `/api/v1/yonetim/personel` | Yetki: SistemYonet | Personel listesi — rolleriyle birlikte. |
| POST | `/api/v1/yonetim/personel` | Yetki: SistemYonet | Personel hesabı açar. |
| GET | `/api/v1/yonetim/personel/devredilebilir-yetkiler` | Yetki: PersonelYonetebilir |  |
| GET | `/api/v1/yonetim/personel/roller` | Yetki: SistemYonet | Roller ve yetki matrisi. |
| POST | `/api/v1/yonetim/personel/roller` | Yetki: SistemYonet |  |
| PUT | `/api/v1/yonetim/personel/roller/{rolId}` | Yetki: SistemYonet | Rolün adını ve açıklamasını günceller. |
| DELETE | `/api/v1/yonetim/personel/roller/{rolId}` | Yetki: SistemYonet | Rolü siler. |
| PUT | `/api/v1/yonetim/personel/roller/{rolId}/yetkiler` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/personel/scopetakiler` | Yetki: PersonelYonetebilir | Devir hedefi olabilecek personel — scope süzgeçli. |
| GET | `/api/v1/yonetim/personel/yetkiler` | Yetki: SistemYonet | Tanımlı tüm yetki kodları — matris başlıkları için. |
| PUT | `/api/v1/yonetim/personel/{kullaniciId}` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/personel/{kullaniciId}/denetim` | Yetki: SistemYonet | Personelin denetim izi — hangi tabloda ne işlem yaptı. |
| PATCH | `/api/v1/yonetim/personel/{kullaniciId}/durum` | Yetki: SistemYonet | Hesap durumunu değiştirir. |
| GET | `/api/v1/yonetim/personel/{kullaniciId}/oturumlar` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/personel/{kullaniciId}/parola` | Yetki: SistemYonet | Parolayı sıfırlar — yönetici yeni parolayı kendisi belirler. |
| POST | `/api/v1/yonetim/personel/{kullaniciId}/roller` | Yetki: SistemYonet | Kullanıcının rollerini tam-replace olarak günceller. |
| GET | `/api/v1/yonetim/personel/{kullaniciId}/tesis-yetkileri` | Yetki: PersonelYonetebilir | Kullanıcının tesis atamaları (b9.md Görev 9.3/9.11). |
| POST | `/api/v1/yonetim/personel/{kullaniciId}/tesis-yetkileri` | Yetki: PersonelYonetebilir |  |
| DELETE | `/api/v1/yonetim/personel/{kullaniciId}/tesis-yetkileri/{atamaId}` | Yetki: PersonelYonetebilir | Tesis yetkisini kaldırır — silmez. |
| GET | `/api/v1/yonetim/puan-kurallari` | Yetki: SistemYonet | Güncel puan kuralları. |
| PUT | `/api/v1/yonetim/puan-kurallari` | Yetki: SistemYonet | Kuralları günceller. |
| POST | `/api/v1/yonetim/puan-kurallari/varsayilana-don` | Yetki: SistemYonet | Varsayılan kurallara döner (v8 §12.1). |
| PUT | `/api/v1/yonetim/vatandas/not/{notId}` | Giriş gerekli | Notu günceller. |
| POST | `/api/v1/yonetim/vatandas/{vatandasId}/not` | Giriş gerekli | Not ekler. |
| GET | `/api/v1/yonetim/vatandas/{vatandasId}/notlar` | Giriş gerekli | Vatandaşın görülebilir notları. |
| GET | `/api/v1/yonetim/vatandaslar` | Yetki: SistemYonet | Vatandaş listesi — ad, TC ya da telefonla aranabilir. |
| GET | `/api/v1/yonetim/vatandaslar/{vatandasId}` | Yetki: SistemYonet | Vatandaş profili — PII maskeli. |
| GET | `/api/v1/yonetim/vatandaslar/{vatandasId}/cocuklar` | Yetki: SistemYonet |  |
| PATCH | `/api/v1/yonetim/vatandaslar/{vatandasId}/durum` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/vatandaslar/{vatandasId}/kilit-ac` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/vatandaslar/{vatandasId}/onaylar` | Yetki: SistemYonet |  |

### Program, rezervasyon, kayıt — yönetim (90)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| PUT | `/api/v1/yoklama/ayar` | Yetki: YoklamaAlabilir |  |
| GET | `/api/v1/yoklama/ayarlar` | Yetki: YoklamaAlabilir | Tanımlı yoklama ayarları. PUT ayar vardı ama okuma endpoint'i yoktu — panel mevcut yöntemi gösteremiyordu. |
| GET | `/api/v1/yoklama/ders/{dersId}` | Yetki: YoklamaAlabilir |  |
| POST | `/api/v1/yoklama/manuel` | Yetki: YoklamaAlabilir | Bir ders için toplu manuel yoklama alır. Aynı katılımcı tekrar gönderilirse mevcut yoklama güncellenir — eğitmen yanlış işaretlediyse düzeltebilmelidir. |
| POST | `/api/v1/yoklama/program-qr/{programId}` | Yetki: YoklamaAlabilir |  |
| GET | `/api/v1/yoklama/programlar` | Yetki: YoklamaAlabilir |  |
| GET | `/api/v1/yoklama/programlar/{programId}/dersler` | Yetki: YoklamaAlabilir | Yoklama ekranında programın dersleri (ders takvimi). |
| POST | `/api/v1/yoklama/qr-okut` | Yetki: YoklamaAlabilir | Vatandaşın QR kodunu tarayarak yoklama alır (eğitmen). Kod signature'ı önce doğrulanır — kurcalanmış kod veritabanına gidilmeden elenir. Dinamik kodlar tek … |
| PUT | `/api/v1/yonetim/dersler/{id}` | Yetki: DersDuzenleyebilir | Dersi günceller (vekil eğitmen, saat kayması). |
| PATCH | `/api/v1/yonetim/dersler/{id}/iptal` | Yetki: DersDuzenleyebilir | Dersi iptal eder. İptal edilen ders telafi sisteminin (Görev 2.10) girdisidir. |
| GET | `/api/v1/yonetim/dis-servisler` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/dis-servisler` | Yetki: SistemYonet | Yeni dış servis tanımlar. API adresi HTTPS olmalıdır — TC numarası gönderilen bir çağrı düz HTTP üzerinden gitmemelidir. Kimlik bilgisi sunucuda encrypt … |
| POST | `/api/v1/yonetim/dis-servisler/donem-baglantisi` | Yetki: SistemYonet | Servisi bir döneme bağlar (v8 §10.4). siraNo çalışma sırasını belirler: ucuz kontroller öne konursa, ilk engelleyici başarısızlıkta pahalı çağrılar yapılmaz. … |
| GET | `/api/v1/yonetim/dis-servisler/donem-baglantisi/{donemId}` | Yetki: SistemYonet | Bir dönemin bağlı servisleri — sıra numarasıyla. |
| GET | `/api/v1/yonetim/dis-servisler/sablon-alanlari` | Yetki: SistemYonet |  |
| PUT | `/api/v1/yonetim/dis-servisler/{id}` | Yetki: SistemYonet | Servis tanımını günceller. Kimlik bilgisi boş gönderilirse mevcut değer korunur — panelde maskeli gösterilen alanın boş dönmesi kimliği silmemelidir. |
| PATCH | `/api/v1/yonetim/dis-servisler/{id}/durum` | Yetki: SistemYonet | Servisi etkinleştirir ya da devre dışı bırakır. |
| GET | `/api/v1/yonetim/donem-turleri` | Yetki: ProgramYonet |  |
| POST | `/api/v1/yonetim/donem-turleri` | Yetki: ProgramYonet | Yeni dönem türü tanımlar. |
| PUT | `/api/v1/yonetim/donem-turleri/{id}` | Yetki: ProgramYonet |  |
| PATCH | `/api/v1/yonetim/donem-turleri/{id}/durum` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/donemler` | Yetki: ProgramYonet | Tüm dönemler (pasifler dahil). |
| POST | `/api/v1/yonetim/donemler` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/donemler/{id}` | Yetki: ProgramYonet | Dönem bilgilerini günceller. Tip DEĞİŞTİRİLEMEZ. |
| PATCH | `/api/v1/yonetim/donemler/{id}/durum` | Yetki: ProgramYonet | Dönemi açar veya kapatır. Silme yoktur. |
| GET | `/api/v1/yonetim/kapasite-havuzlari` | Yetki: ProgramYonet | Havuzları listeler. Pasifler dahildir. Kontenjan yönteminde HAVUZ_PAYLASIMLI seçilirken havuz seçtirmek için gerekir — bu endpoint olmadan panelde seçim … |
| POST | `/api/v1/yonetim/kapasite-havuzlari` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/kapasite-havuzlari/{id}` | Yetki: ProgramYonet | Havuzu günceller. Kapasite mevcut toplam kaydın altına indirilemez. |
| PATCH | `/api/v1/yonetim/kapasite-havuzlari/{id}/durum` | Yetki: ProgramYonet | Havuzu açar veya kapatır. Silme yoktur — programlar başvurur. |
| GET | `/api/v1/yonetim/kategoriler` | Yetki: ProgramYonet | Tüm kategoriler — kurumId dahil. |
| POST | `/api/v1/yonetim/kategoriler` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/kategoriler/{id}` | Yetki: ProgramYonet |  |
| PATCH | `/api/v1/yonetim/kategoriler/{id}/durum` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/katilim-limiti-kurallari` | Yetki: ProgramYonet | Tüm kurallar (pasifler dahil). |
| POST | `/api/v1/yonetim/katilim-limiti-kurallari` | Yetki: ProgramYonet | Yeni kural tanımlar. |
| PUT | `/api/v1/yonetim/katilim-limiti-kurallari/{id}` | Yetki: ProgramYonet | Kuralı günceller. |
| DELETE | `/api/v1/yonetim/katilim-limiti-kurallari/{id}` | Yetki: ProgramYonet | Kuralı siler. |
| POST | `/api/v1/yonetim/katilim-limiti-kurallari/{id}/durum` | Yetki: ProgramYonet |  |
| PATCH | `/api/v1/yonetim/katilim-limiti-kurallari/{id}/durum` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/kayit-ayarlari` | Yetki: SistemYonet | Güncel ayarlar. |
| PUT | `/api/v1/yonetim/kayit-ayarlari` | Yetki: SistemYonet | Ayarları günceller. |
| GET | `/api/v1/yonetim/kayitlar` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/kayitlar/basvuru-disa-aktarim` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/kayitlar/durum-sayimlari` | Yetki: ProgramYonet | Durum bazlı kayıt sayıları — liste başlığındaki özet. |
| GET | `/api/v1/yonetim/kayitlar/{kayitId}/basvuru` | Yetki: ProgramYonet |  |
| POST | `/api/v1/yonetim/kayitlar/{kayitId}/iptal` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/kayitlar/{kayitId}/onaylar` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/kontenjan/program/{programId}` | Yetki: ProgramYonet | Programın anlık kontenjan durumu — segment dağılımı ve varsa havuz bilgisiyle birlikte. |
| PUT | `/api/v1/yonetim/kontenjan/program/{programId}/dilimler` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/kontenjan/program/{programId}/yontem` | Yetki: ProgramYonet | Programın kontenjan hesap yöntemini belirler. FORMUL seçilirse ifade önce doğrulanır (yalnızca dört işlem, parantez, sayı ve tanımlı değişkenler) ve kontenjan … |
| GET | `/api/v1/yonetim/program-onay-metinleri` | Yetki: SistemYonet | Tüm sürümler — aile başına yeniden eskiye. |
| POST | `/api/v1/yonetim/program-onay-metinleri` | Yetki: SistemYonet | Taslak oluşturur (yeni metin ya da mevcut metnin yeni sürümü). |
| PUT | `/api/v1/yonetim/program-onay-metinleri/{id}` | Yetki: SistemYonet | Taslağı günceller. |
| POST | `/api/v1/yonetim/program-onay-metinleri/{id}/yayinla` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/programlar` | Yetki: ProgramOlusturabilir | Tüm programlar (taslaklar dahil) — kurumId ile. |
| POST | `/api/v1/yonetim/programlar` | Yetki: ProgramOlusturabilir | Yeni program tanımlar. Ders takvimi program tarihlerinden türetilir (dersleriUret ile kapatılabilir). |
| GET | `/api/v1/yonetim/programlar/{id}` | Yetki: ProgramOlusturabilir | Program detayı — etkin kurum (kademeli devralma) dahil. |
| PUT | `/api/v1/yonetim/programlar/{id}` | Yetki: ProgramOlusturabilir |  |
| PUT | `/api/v1/yonetim/programlar/{id}/basvuru-formu` | Yetki: ProgramYonet | Başvuru formu sekmesi: sabit alan havuzundan seçim + serbest sorular, tam-replace. |
| GET | `/api/v1/yonetim/programlar/{id}/dersler` | Yetki: ProgramOlusturabilir | Programın ders takvimi. |
| POST | `/api/v1/yonetim/programlar/{id}/dersleri-uret` | Yetki: ProgramYonet | Eksik ders oturumlarını üretir. İşlem idempotenttir: mevcut dersler korunur, yalnızca eksik tarihler eklenir. |
| PATCH | `/api/v1/yonetim/programlar/{id}/durum` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/programlar/{id}/duzenleme` | Yetki: ProgramOlusturabilir |  |
| PUT | `/api/v1/yonetim/programlar/{id}/gruplar` | Yetki: ProgramYonet | Seanslar sekmesi: program içi gruplar — liste tam-replace, sıra listedeki sıradır. Grubu olan programın kontenjanı grupların toplamıdır. |
| PUT | `/api/v1/yonetim/programlar/{id}/icerik` | Yetki: ProgramOlusturabilir |  |
| PUT | `/api/v1/yonetim/programlar/{id}/kurallar` | Yetki: ProgramOlusturabilir | Kurallar sekmesi: iptal penceresi, yaş esası, bekleme limiti. |
| PUT | `/api/v1/yonetim/programlar/{id}/medya` | Yetki: ProgramOlusturabilir | Medya sekmesi: en fazla 10 görsel/YouTube öğesi, liste sırası gösterim sırası, ilk görsel kapak. Tam-replace — boş liste vitrini temizler. |
| PUT | `/api/v1/yonetim/programlar/{id}/odul-puani` | Yetki: ProgramOlusturabilir |  |
| PUT | `/api/v1/yonetim/programlar/{id}/onay-maddeleri` | Yetki: ProgramYonet | Onay metinleri sekmesi (uyarlama Aşama 11) — maddelerin tamamı, sırayla. |
| PUT | `/api/v1/yonetim/programlar/{id}/seo` | Yetki: ProgramOlusturabilir |  |
| GET | `/api/v1/yonetim/seanslar` | Yetki: ProgramYonet | Programın belirli aralıktaki seansları. |
| POST | `/api/v1/yonetim/seanslar` | Yetki: ProgramYonet | Yeni seans tanımlar. |
| PUT | `/api/v1/yonetim/seanslar/{id}` | Yetki: ProgramYonet | Seansı günceller. |
| POST | `/api/v1/yonetim/seanslar/{id}/durum` | Yetki: ProgramYonet | Seansı kapatır (bakım/tatil/iptal) veya yeniden açar. |
| GET | `/api/v1/yonetim/takvim-ozel-gunleri` | Yetki: ProgramYonet | Aralıktaki özel günler. |
| POST | `/api/v1/yonetim/takvim-ozel-gunleri` | Yetki: ProgramYonet | Özel gün tanımlar. |
| DELETE | `/api/v1/yonetim/takvim-ozel-gunleri/{id}` | Yetki: ProgramYonet | Özel günü kaldırır. |
| PUT | `/api/v1/yonetim/telafi/ayar` | Yetki: ProgramYonet | Telafi kurallarını tanımlar (program ya da kategori kapsamında). Ayar yoksa telafi KAPALIDIR — sessiz bir varsayılan, tanımsız kurslarda planlanmamış seans … |
| GET | `/api/v1/yonetim/telafi/ayarlar` | Yetki: DersDuzenleyebilir | Tanımlı telafi kuralları — telafi seansı açan eğitmen yürürlükteki kuralı görmeli. Program bazlı ayarlar tesis scope'uyla süzülür, GLOBAL ayar herkeste … |
| POST | `/api/v1/yonetim/telafi/seans` | Yetki: DersDuzenleyebilir |  |
| GET | `/api/v1/yonetim/telafi/talepler` | Yetki: ProgramYonet |  |
| POST | `/api/v1/yonetim/telafi/{talepId}/iptal` | Yetki: ProgramYonet |  |
| POST | `/api/v1/yonetim/telafi/{talepId}/onayla` | Yetki: ProgramYonet | Talebi onaylar ve uygun bir seansa yerleştirir. Seans/ders belirtilmezse en yakın uygun seans seçilir. Yerleşim atomiktir: iki personel aynı anda onaylasa bile … |
| POST | `/api/v1/yonetim/telafi/{talepId}/reddet` | Yetki: ProgramYonet | Talebi reddeder. Reddedilen talep hakkı tüketmez. |
| POST | `/api/v1/yonetim/telafi/{talepId}/yerlestir` | Yetki: ProgramYonet | Onaylanmış ama yerleşmemiş talebi seansa yerleştirir. Yeni seans açıldığında bekleyenler için. |
| GET | `/api/v1/yonetim/uygunluk-kriterleri` | Yetki: ProgramYonet | Bir programın veya kategorinin kendi kriterleri (devralma çözülmemiş). Sahip tekil verilir. |
| POST | `/api/v1/yonetim/uygunluk-kriterleri` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/uygunluk-kriterleri/etkin/{programId}` | Yetki: ProgramYonet | Programa uygulanacak ETKİN kriterler — kategori devralması çözülmüş hâlde. "Bu programda hangi kurallar geçerli" sorusunun yanıtı. |
| PUT | `/api/v1/yonetim/uygunluk-kriterleri/{id}` | Yetki: ProgramYonet | Kriteri günceller. Tip ve sahip DEĞİŞTİRİLEMEZ. |
| PATCH | `/api/v1/yonetim/uygunluk-kriterleri/{id}/durum` | Yetki: ProgramYonet | Kriteri açar veya kapatır. Silme yerine pasifleştirme: geçmiş kayıtların hangi kurallarla alındığı denetlenebilir kalır. |

### Ödeme, fiyat, iade, indirim — yönetim (46)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/dashboard` | Yetki: DashboardGorebilir | Kullanıcının dashboard'u. Yalnızca kendi widget'ları döner — dashboard kişiseldir. |
| POST | `/api/v1/dashboard/widget` | Yetki: DashboardGorebilir | Dashboard'a widget ekler. |
| PUT | `/api/v1/dashboard/widget/{widgetId}` | Yetki: DashboardGorebilir | Widget ayarlarını ve yerleşimini günceller. |
| DELETE | `/api/v1/dashboard/widget/{widgetId}` | Yetki: DashboardGorebilir | Widget'ı dashboard'dan kaldırır. |
| PUT | `/api/v1/dashboard/yerlesim` | Yetki: DashboardGorebilir |  |
| GET | `/api/v1/rapor/ciro` | Yetki: RaporFinansGoruntule |  |
| GET | `/api/v1/rapor/karsilastirma` | Yetki: RaporFinansGoruntule |  |
| GET | `/api/v1/rapor/muhasebe-queue` | Yetki: SistemYonet |  |
| GET | `/api/v1/rapor/mutabakat/{posId}` | Yetki: SistemYonet |  |
| GET | `/api/v1/rapor/pos-ciro` | Yetki: RaporFinansGoruntule |  |
| GET | `/api/v1/rapor/pos-kategori` | Yetki: RaporFinansGoruntule | POS + kategori kırılımı — "Ziraat POS'tan yüzme tahsilatı". |
| GET | `/api/v1/yonetim/fiyat/eksenler` | Yetki: ProgramYonet | Tanımlı fiyat eksenlerini listeler. |
| POST | `/api/v1/yonetim/fiyat/eksenler` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/fiyat/eksenler/{eksenId}/degerler` | Yetki: ProgramYonet | Bir eksenin değerlerini listeler. |
| POST | `/api/v1/yonetim/fiyat/eksenler/{eksenId}/degerler` | Yetki: ProgramYonet | Mevcut eksene değer ekler. |
| GET | `/api/v1/yonetim/fiyat/gecmis/{fiyatTanimiId}` | Yetki: ProgramYonet | Fiyat sürüm geçmişi — "o tarihte fiyat neydi" sorusunun kaynağı. Arşiv değiştirilemez: her sürüm o anki tüm yapıyı taşır. |
| GET | `/api/v1/yonetim/fiyat/tanim/{programId}` | Yetki: ProgramYonet | Programa uygulanan fiyat tanımı (kademeli çözüm sonucu). |
| PUT | `/api/v1/yonetim/fiyat/yapi` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/iade/basarisiz` | Yetki: ProgramYonet | Ödemesi başarısız olan iadeler. RED'den ayrı listelenir: hak tanınmıştır, teknik bir arıza vardır ve personel müdahalesi gerekir. |
| GET | `/api/v1/yonetim/iade/politika` | Yetki: ProgramYonet | İade politikası tanımlar (program ya da kategori kapsamında). Politika yoksa tam iade + talep-onay varsayılır — sessizce iadeyi kapatmak, vatandaşın parasını … |
| PUT | `/api/v1/yonetim/iade/politika` | Yetki: ProgramYonet |  |
| POST | `/api/v1/yonetim/iade/talep` | Yetki: ProgramYonet | Yönetim iadesi açar — vatandaş talebi olmadan (ör. program iptali). |
| GET | `/api/v1/yonetim/iade/talepler` | Yetki: ProgramYonet | Onay bekleyen iade talepleri — personel kuyruğu. |
| POST | `/api/v1/yonetim/iade/{iadeId}/onayla` | Yetki: ProgramYonet | İadeyi onaylar ve aynı işlemde POS iadesini yürütür. Onay ile ödeme ayrılsaydı, onaylanmış ama parası gönderilmemiş talepler birikir ve kimse fark etmezdi. |
| POST | `/api/v1/yonetim/iade/{iadeId}/reddet` | Yetki: ProgramYonet | İadeyi reddeder. |
| POST | `/api/v1/yonetim/iade/{iadeId}/yeniden-dene` | Yetki: ProgramYonet | Başarısız POS iadesini yeniden dener ya da gider pusulasına çevirir. POS sürekli hata veriyorsa gider pusulası, vatandaşın parasını almasının tek yolu … |
| GET | `/api/v1/yonetim/indirim/basvurular` | Yetki: ProgramYonet | Onay bekleyen başvurular — personel kuyruğu. |
| POST | `/api/v1/yonetim/indirim/basvurular/{hakId}/onayla` | Yetki: ProgramYonet | Başvuruyu onaylar. |
| POST | `/api/v1/yonetim/indirim/basvurular/{hakId}/reddet` | Yetki: ProgramYonet | Başvuruyu reddeder. Red, SURESI_DOLDU'dan farklıdır: reddedilen başvuru hiç hak doğurmamıştır, süresi dolan geçmişte geçerliydi. |
| GET | `/api/v1/yonetim/indirim/birlesme` | Yetki: ProgramYonet | Yürürlükteki birleşme kuralı (sistem geneli). PUT birlesme vardı ama okuma endpoint'i yoktu — panel mevcut kuralı gösteremiyordu. null dönerse kural … |
| PUT | `/api/v1/yonetim/indirim/birlesme` | Yetki: ProgramYonet | Birleşme kuralını tanımlar (sistem geneli ya da kategori bazlı). Kategori kuralı sistem genelinin yerine geçer. |
| GET | `/api/v1/yonetim/indirim/tanimlar` | Yetki: ProgramYonet | Tanımlı indirimleri listeler. |
| POST | `/api/v1/yonetim/indirim/tanimlar` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/indirim/tanimlar/{indirimId}` | Yetki: ProgramYonet |  |
| PATCH | `/api/v1/yonetim/indirim/tanimlar/{indirimId}/durum` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/indirim/tanimlar/{indirimId}/kapsamlar` | Yetki: ProgramYonet | Bir indirimin kapsamları. Neden eklendi: tanım listesi entity döndürüyor ve kapsamlar navigation property yüklenmediği için yanıtta hiç görünmüyordu. Oysa … |
| GET | `/api/v1/yonetim/odemeler` | Yetki: SistemYonet | Ödemeler — en yeniden eskiye. Süzgeçler isteğe bağlıdır ve AND ile birleşir. |
| GET | `/api/v1/yonetim/pos-tanimlari` | Yetki: SistemYonet | Tanımlı POS'ları listeler. |
| POST | `/api/v1/yonetim/pos-tanimlari` | Yetki: SistemYonet | Yeni POS tanımlar. varsayilanMi true ise aynı kapsamdaki diğer varsayılanların işareti kaldırılır — iki varsayılan olsaydı eşlenmemiş kategorinin ödemesi hangi … |
| GET | `/api/v1/yonetim/pos-tanimlari/eslemeler` | Yetki: SistemYonet | Kategori-POS eşlemelerini listeler. |
| PUT | `/api/v1/yonetim/pos-tanimlari/eslemeler` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/pos-tanimlari/providerlar` | Yetki: SistemYonet | Adaptörü YAZILMIŞ provider'lar. Neden gerekli: PosProvider enum'u yedi değer taşır ama çalışma zamanında yalnızca adaptörü kayıtlı olanlar kullanılabilir. … |
| GET | `/api/v1/yonetim/pos-tanimlari/{id}` | Yetki: SistemYonet | Tek bir POS tanımı. |
| PUT | `/api/v1/yonetim/pos-tanimlari/{id}` | Yetki: SistemYonet | POS tanımını günceller. Kimlik alanları boş bırakılırsa mevcut değerler korunur. |
| PATCH | `/api/v1/yonetim/pos-tanimlari/{id}/durum` | Yetki: SistemYonet | POS'u etkinleştirir / devre dışı bırakır. Pasifleştirilen POS varsayılanlığını da kaybeder. |
| POST | `/api/v1/yonetim/pos-tanimlari/{id}/varsayilan` | Yetki: SistemYonet | POS'u varsayılan yapar. Eşlemesi olmayan kategorilerin ödemesi buraya yönlenir. |

### Bakiye ve kupon — yönetim (11)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| POST | `/api/v1/yonetim/bakiye/{vatandasId}/el-koy` | Yetki: SistemYonet | Bakiyeden el koyar (ceza, hatalı yükleme düzeltmesi). |
| GET | `/api/v1/yonetim/bakiye/{vatandasId}/hareketler` | Yetki: SistemYonet | Vatandaşın hareket geçmişi (yönetim görünümü). |
| GET | `/api/v1/yonetim/bakiye/{vatandasId}/tutarlilik` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/bakiye/{vatandasId}/yukle` | Yetki: SistemYonet | Vatandaşa bakiye yükler. |
| GET | `/api/v1/yonetim/kuponlar` | Yetki: SistemYonet | Tüm kuponlar. |
| POST | `/api/v1/yonetim/kuponlar` | Yetki: SistemYonet | Tek kupon tanımlar. |
| POST | `/api/v1/yonetim/kuponlar/toplu-uret` | Yetki: SistemYonet |  |
| PUT | `/api/v1/yonetim/kuponlar/{id}` | Yetki: SistemYonet | Kuponu günceller (kod, tip ve değer değişmez). |
| DELETE | `/api/v1/yonetim/kuponlar/{id}` | Yetki: SistemYonet | Kuponu siler. Kullanılmış kupon silinemez: kullanım kayıtları öksüz kalır ve geçmiş indirimlerin gerekçesi kaybolurdu. |
| POST | `/api/v1/yonetim/kuponlar/{id}/ata` | Yetki: SistemYonet | Kuponu kişiye/gruba atar. |
| POST | `/api/v1/yonetim/kuponlar/{id}/durum` | Yetki: SistemYonet | Kuponu aktifleştirir/pasifleştirir. Pasifleştirmek silmekten yeğdir: kullanılmış kuponun kaydı geçmiş işlemlerin gerekçesidir. |

### Bildirim ve destek (ticket) — yönetim (37)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/yonetim/bildirim-log` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/bildirim-olaylari` | Yetki: SistemYonet | Olay katalogu. |
| POST | `/api/v1/yonetim/bildirim-olaylari` | Yetki: SistemYonet | Olay tanımlar. |
| POST | `/api/v1/yonetim/bildirim-olaylari/tetikle` | Yetki: SistemYonet | Bir olayı elle tetikler — test gönderimi. |
| GET | `/api/v1/yonetim/bildirim-providerlari` | Yetki: SistemYonet | Tanımlı provider'lar. |
| POST | `/api/v1/yonetim/bildirim-providerlari` | Yetki: SistemYonet | Provider tanımlar. |
| GET | `/api/v1/yonetim/bildirim-providerlari/aktif` | Yetki: SistemYonet | Bir kanalda hangi provider'ın kullanılacağını gösterir. |
| POST | `/api/v1/yonetim/bildirim-providerlari/test` | Yetki: SistemYonet | Test mesajı gönderir (b6.md Görev 6.1 kabul kriteri). |
| GET | `/api/v1/yonetim/bildirim-sablonlari` | Yetki: SistemYonet | Şablonlar. |
| POST | `/api/v1/yonetim/bildirim-sablonlari` | Yetki: SistemYonet | Şablon tanımlar. |
| POST | `/api/v1/yonetim/bildirim-sablonlari/onizleme` | Yetki: SistemYonet | Şablonu örnek veriyle render eder — canlı önizleme. |
| PUT | `/api/v1/yonetim/bildirim-sablonlari/{sablonId}` | Yetki: SistemYonet | Şablon içeriğini değiştirir — yeni sürüm üretir. |
| POST | `/api/v1/yonetim/bildirim-sablonlari/{sablonId}/onayla` | Yetki: SistemYonet | Şablonu onaylar. Makine çevirisi taslağı onaylanana kadar gönderilmez (gönderim Türkçe şablona düşer). |
| POST | `/api/v1/yonetim/bildirim-sablonlari/{sablonId}/surum/{surumNo}/geri-al` | Yetki: SistemYonet | Eski sürüme döner. |
| GET | `/api/v1/yonetim/bildirim-sablonlari/{sablonId}/surumler` | Yetki: SistemYonet | Sürüm geçmişi. |
| GET | `/api/v1/yonetim/program-bildirim-ayarlari` | Yetki: SistemYonet | Tanımlı bağlamalar. |
| POST | `/api/v1/yonetim/program-bildirim-ayarlari` | Yetki: SistemYonet | Şablon bağlama (çoklu gönderim). |
| GET | `/api/v1/yonetim/programlar/{programId}/bildirimler` | Yetki: ProgramYonet | Olay başına seçim, devralınan bağlama, hatırlatma günü ve özel şablonlar. |
| PUT | `/api/v1/yonetim/programlar/{programId}/bildirimler/hatirlatma` | Yetki: ProgramYonet | Hatırlatma kaç gün önce gitsin — null varsayılana (1 gün) döndürür. |
| PUT | `/api/v1/yonetim/programlar/{programId}/bildirimler/olaylar/{olayKodu}` | Yetki: ProgramYonet | Bir olayın program kademesi — tam-replace. |
| POST | `/api/v1/yonetim/programlar/{programId}/bildirimler/sablonlar` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/programlar/{programId}/bildirimler/sablonlar/{sablonId}` | Yetki: ProgramYonet | Özel metni günceller — yeni sürüm. Genel şablon bu endpoint'ten değiştirilemez (404). |
| GET | `/api/v1/yonetim/programlar/{programId}/toplu-mesajlar` | Yetki: ProgramYonet | Programın son toplu mesajları ve teslim özetleri (en yeni önce, en fazla 50). |
| POST | `/api/v1/yonetim/programlar/{programId}/toplu-mesajlar` | Yetki: ProgramYonet | Toplu mesajı queue'ya alır — dağıtım outbox üzerinden dakikalar içinde. |
| GET | `/api/v1/yonetim/programlar/{programId}/toplu-mesajlar/alici-sayisi` | Yetki: ProgramYonet | Göndermeden önce: seçilen hedefte kaç kişiye gidecek. |
| GET | `/api/v1/yonetim/programlar/{programId}/toplu-mesajlar/taslaklar` | Yetki: ProgramYonet |  |
| POST | `/api/v1/yonetim/programlar/{programId}/toplu-mesajlar/{gonderimId}/iptal` | Yetki: ProgramYonet | Dağıtılmamış (KUYRUKTA) toplu mesajı iptal eder — hiç bildirim gitmez. |
| GET | `/api/v1/yonetim/ticket` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/ticket/birimler` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/ticket/kategori` | Yetki: SistemYonet | Ticket kategorisi tanımlar. |
| PUT | `/api/v1/yonetim/ticket/kategori/{kategoriId}` | Yetki: SistemYonet | Kategori günceller — tam-replace. |
| PATCH | `/api/v1/yonetim/ticket/kategori/{kategoriId}/durum` | Yetki: SistemYonet | Kategoriyi aktifleştirir/pasifleştirir. |
| GET | `/api/v1/yonetim/ticket/kategoriler` | Yetki: SistemYonet |  |
| GET | `/api/v1/yonetim/ticket/{ticketId}` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/ticket/{ticketId}/ata` | Yetki: SistemYonet | Elle atama — kuralı ezer. |
| POST | `/api/v1/yonetim/ticket/{ticketId}/durum` | Yetki: SistemYonet | Durum değiştirir. |
| POST | `/api/v1/yonetim/ticket/{ticketId}/mesaj` | Yetki: SistemYonet | Personel yanıtı ya da iç not. |

### Değerlendirme, anket, favori — yönetim (18)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/rapor/anket` | Yetki: ProgramYonet | Anket sonuçlarını kategori/kurum kırılımıyla döner. |
| GET | `/api/v1/yonetim/anket-sablonlari` | Yetki: ProgramYonet | Tanımlı anket şablonları. |
| POST | `/api/v1/yonetim/anket-sablonlari` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/anket-sablonlari/{sablonId}` | Yetki: ProgramYonet | Şablon başlığını günceller. |
| PATCH | `/api/v1/yonetim/anket-sablonlari/{sablonId}/durum` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/anket-sablonlari/{sablonId}/sorular` | Yetki: ProgramYonet | Şablonun soruları. |
| POST | `/api/v1/yonetim/anket-sablonlari/{sablonId}/sorular` | Yetki: ProgramYonet |  |
| PUT | `/api/v1/yonetim/anket-sablonlari/{sablonId}/sorular/{soruId}` | Yetki: ProgramYonet | Soruyu tam değiştirir (gövde soru eklemeyle aynı). |
| DELETE | `/api/v1/yonetim/anket-sablonlari/{sablonId}/sorular/{soruId}` | Yetki: ProgramYonet | Soruyu siler. |
| GET | `/api/v1/yonetim/degerlendirme` | Yetki: ProgramYonet | Duruma göre değerlendirme listesi. |
| GET | `/api/v1/yonetim/degerlendirme/bildirilenler` | Yetki: ProgramYonet | Bildirilmiş yorumlar — moderasyon kuyruğu. |
| POST | `/api/v1/yonetim/degerlendirme/{degerlendirmeId}/gizle` | Yetki: ProgramYonet |  |
| POST | `/api/v1/yonetim/degerlendirme/{degerlendirmeId}/yayinla` | Yetki: ProgramYonet | Gizlenmiş ya da bildirilmiş yorumu yayına alır. |
| GET | `/api/v1/yonetim/performans` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/performans/egitmen/{egitmenId}` | Yetki: ProgramYonet | Bir eğitmenin karneleri. |
| POST | `/api/v1/yonetim/performans/egitmen/{egitmenId}/uret` | Yetki: ProgramYonet | Tek bir eğitmen için verilen aralıkta karne üretir. |
| POST | `/api/v1/yonetim/performans/uret` | Yetki: ProgramYonet |  |
| GET | `/api/v1/yonetim/performans/{raporId}` | Yetki: ProgramYonet | Tek bir raporun ayrıntısı. |

### Tesis, spor dalı, eğitmen — yönetim (18)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/yonetim/egitmenler` | Yetki: EgitmenYonet | Eğitmen listesi — pasifler dahil. |
| POST | `/api/v1/yonetim/egitmenler` | Yetki: EgitmenYonet | Eğitmen profili oluşturur. |
| PUT | `/api/v1/yonetim/egitmenler/{id}` | Yetki: EgitmenYonet | Profil bilgilerini günceller. |
| POST | `/api/v1/yonetim/egitmenler/{id}/atama` | Yetki: EgitmenYonet |  |
| DELETE | `/api/v1/yonetim/egitmenler/{id}/atama/{atamaId}` | Yetki: EgitmenYonet |  |
| PATCH | `/api/v1/yonetim/egitmenler/{id}/durum` | Yetki: EgitmenYonet |  |
| GET | `/api/v1/yonetim/spor-dallari` | Yetki: TesisYonet | Tüm branşlar (pasifler dahil). |
| POST | `/api/v1/yonetim/spor-dallari` | Yetki: TesisYonet |  |
| PUT | `/api/v1/yonetim/spor-dallari/{id}` | Yetki: TesisYonet |  |
| PUT | `/api/v1/yonetim/tesis-hizmetleri/{id}` | Yetki: TesisYonet |  |
| PATCH | `/api/v1/yonetim/tesis-hizmetleri/{id}/durum` | Yetki: TesisYonet | Hizmeti açar veya kapatır. Varsayılan olarak alt ağaç da aynı duruma gelir — üst kalem kapalıyken altları açık kalırsa vatandaş erişilemeyen bir hizmeti … |
| PATCH | `/api/v1/yonetim/tesis-hizmetleri/{id}/tasi` | Yetki: TesisYonet | Hizmeti hiyerarşide taşır. yeniUstHizmetId null ise köke çıkarılır. |
| GET | `/api/v1/yonetim/tesisler` | Yetki: TesisYonet | Tüm tesisler (pasifler dahil). |
| POST | `/api/v1/yonetim/tesisler` | Yetki: TesisYonet | Yeni tesis tanımlar. Slug verilmezse addan türetilir ve sonradan DEĞİŞTİRİLEMEZ. |
| PUT | `/api/v1/yonetim/tesisler/{id}` | Yetki: TesisYonet |  |
| PATCH | `/api/v1/yonetim/tesisler/{id}/durum` | Yetki: TesisYonet | Tesisi açar veya pasife alır. Silme yoktur. |
| GET | `/api/v1/yonetim/tesisler/{id}/hizmetler` | Yetki: TesisYonet | Tesisin tüm hizmetleri — kurumId dahil. |
| POST | `/api/v1/yonetim/tesisler/{id}/hizmetler` | Yetki: TesisYonet | Tesise hizmet ekler. ustHizmetId verilirse alt kırılım olur (ör. "Tenis" altına "Açık Kort"). |

### İçerik (CMS) — yönetim (24)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/yonetim/icerik/bloklar` | Yetki: SistemYonet | Sayfa bloklarını listeler (yönetim). |
| POST | `/api/v1/yonetim/icerik/bloklar` | Yetki: SistemYonet | Blok ekler. |
| PUT | `/api/v1/yonetim/icerik/bloklar/{blokId}` | Yetki: SistemYonet |  |
| DELETE | `/api/v1/yonetim/icerik/bloklar/{blokId}` | Yetki: SistemYonet |  |
| PATCH | `/api/v1/yonetim/icerik/bloklar/{blokId}/durum` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/icerik/bloklar/{blokId}/sirala` | Yetki: SistemYonet | Blok sırasını değiştirir (sürükle-bırak). |
| GET | `/api/v1/yonetim/icerik/kategoriler` | Yetki: SistemYonet |  |
| POST | `/api/v1/yonetim/icerik/kategoriler` | Yetki: SistemYonet | Kategori tanımlar. |
| PUT | `/api/v1/yonetim/icerik/kategoriler/{kategoriId}` | Yetki: SistemYonet |  |
| PATCH | `/api/v1/yonetim/icerik/kategoriler/{kategoriId}/durum` | Yetki: SistemYonet | Kategoriyi açar/kapatır. |
| GET | `/api/v1/yonetim/icerik/menuler` | Yetki: SistemYonet | Menü öğeleri — pasifler dahil, konum süzgeçli. |
| POST | `/api/v1/yonetim/icerik/menuler` | Yetki: SistemYonet | Menü öğesi ekler. |
| PUT | `/api/v1/yonetim/icerik/menuler/{menuId}` | Yetki: SistemYonet | Menü öğesi günceller. |
| DELETE | `/api/v1/yonetim/icerik/menuler/{menuId}` | Yetki: SistemYonet |  |
| PATCH | `/api/v1/yonetim/icerik/menuler/{menuId}/gizle` | Yetki: SistemYonet |  |
| PATCH | `/api/v1/yonetim/icerik/menuler/{menuId}/goster` | Yetki: SistemYonet | Gizlenmiş menü öğesini yeniden gösterir. |
| GET | `/api/v1/yonetim/icerik/sayfalar` | Yetki: SistemYonet | İçerik listesi (tüm durumlar). |
| POST | `/api/v1/yonetim/icerik/sayfalar` | Yetki: SistemYonet | Yeni içerik oluşturur (taslak). |
| GET | `/api/v1/yonetim/icerik/sayfalar/{sayfaId}` | Yetki: SistemYonet |  |
| PUT | `/api/v1/yonetim/icerik/sayfalar/{sayfaId}` | Yetki: SistemYonet | İçeriği günceller. |
| POST | `/api/v1/yonetim/icerik/sayfalar/{sayfaId}/arsivle` | Yetki: SistemYonet | İçeriği arşivler. |
| POST | `/api/v1/yonetim/icerik/sayfalar/{sayfaId}/yayinla` | Yetki: SistemYonet | İçeriği yayına alır. |
| GET | `/api/v1/yonetim/icerik/tema` | Yetki: SistemYonet |  |
| PUT | `/api/v1/yonetim/icerik/tema` | Yetki: SistemYonet | Tema ayarı tanımlar ya da günceller. |

### Dosya ve medya — yönetim (11)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/yonetim/belge-log/suresi-dolanlar` | Yetki: SistemYonet | Geçerliliği yaklaşan ya da dolmuş belgeler — iş kuyruğu. |
| GET | `/api/v1/yonetim/belge-log/tarama-bekleyenler` | Yetki: SistemYonet | Taranmayı bekleyen belgeler — arıza kuyruğu. |
| GET | `/api/v1/yonetim/belge-log/vatandas/{vatandasId}` | Yetki: SistemYonet | Bir vatandaşın belgeleri. |
| GET | `/api/v1/yonetim/belge-log/{belgeId}` | Yetki: SistemYonet | Bir belgenin erişim geçmişi. |
| GET | `/api/v1/yonetim/medya` | Yetki: SistemYonet | Kütüphaneyi listeler (yıl/ay/tip/arama filtreleriyle). |
| POST | `/api/v1/yonetim/medya/yukle` | Yetki: SistemYonet |  |
| PUT | `/api/v1/yonetim/medya/{id}` | Yetki: SistemYonet | Görünen adı ve erişim düzeyini günceller. |
| DELETE | `/api/v1/yonetim/medya/{id}` | Yetki: SistemYonet | Dosyayı hem kayıttan hem object storage'dan siler. |
| POST | `/api/v1/yonetim/medya/{id}/tamamla` | Yetki: SistemYonet | Yüklemeyi tamamlar: içerik doğrulanır ve virüs taraması yapılır. |
| PUT | `/api/v1/yonetim/medya/{id}/tasi` | Yetki: SistemYonet | Dosyayı mantıksal klasöre taşır. Depolama yolu değişmez — yoksa dosyaya verilmiş bağlantılar kırılırdı. |
| GET | `/api/v1/yonetim/medya/{id}/url` | Yetki: SistemYonet | Dosyanın erişim adresi. |

### Dil ve çeviri — yönetim (11)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/ceviriler` | Yetki: CeviriYonet | Çevirileri sayfalı listeler. |
| PUT | `/api/v1/ceviriler` | Yetki: CeviriYonet | Çeviriyi kaydeder (upsert). Aynı varlık/alan/dil için mevcut kayıt güncellenir. |
| GET | `/api/v1/ceviriler/eksikler` | Yetki: CeviriYonet | Eksik çeviri raporu: zorunlu dillerde çevirisi olmayan alanlar. |
| DELETE | `/api/v1/ceviriler/{id}` | Yetki: CeviriYonet |  |
| POST | `/api/v1/diller` | Yetki: DilYonet | Yeni dil tanımlar. Şema değişikliği gerekmez. |
| PUT | `/api/v1/diller/{id}` | Yetki: DilYonet | Dil bilgilerini günceller. Kod değiştirilemez. |
| PATCH | `/api/v1/diller/{id}/durum` | Yetki: DilYonet | Dili aktifleştirir veya pasife alır. |
| POST | `/api/v1/diller/{id}/varsayilan-yap` | Yetki: DilYonet | Bu dili varsayılan (fallback) yapar. Önceki varsayılan otomatik düşürülür. |
| GET | `/api/v1/sistem-metinleri` | Yetki: CeviriYonet | Sistem metinlerini sayfalı listeler. |
| PUT | `/api/v1/sistem-metinleri` | Yetki: CeviriYonet | Sistem metnini kaydeder (upsert). Aynı key/dil çifti güncellenir. |
| DELETE | `/api/v1/sistem-metinleri/{id}` | Yetki: CeviriYonet |  |

### Güvenlik (captcha) — yönetim (2)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/captcha/ayarlar` | Yetki: CaptchaYonet | Yönetim görünümü — secret key dönmez, yalnızca girilmiş olup olmadığı. |
| PUT | `/api/v1/captcha/ayarlar` | Yetki: CaptchaYonet |  |

### Kurumlar — yönetim (4)

| Yöntem | Yol | Erişim | Açıklama |
|---|---|---|---|
| GET | `/api/v1/kurumlar` | Yetki: KurumYonet |  |
| POST | `/api/v1/kurumlar` | Yetki: KurumYonet | Yeni kurum tanımlar. |
| PUT | `/api/v1/kurumlar/{id}` | Yetki: KurumYonet | Kurum bilgilerini günceller. Kod değiştirilemez. |
| PATCH | `/api/v1/kurumlar/{id}/durum` | Yetki: KurumYonet | Kurumu aktifleştirir veya pasifleştirir. Silme desteklenmez — geçmiş kayıtlar bu kuruma başvurur. |

## Mobilde tanımlı ama backend'de olmayan uçlar

`LiveEndpoints`'te ileriye dönük tanımlı; canlı sunucu 404 döner, uyarlayıcı eski davranışa düşer.

| Mobil sabit | Yol |
|---|---|
| `LiveEndpoints.notificationRead` | `/api/v1/bildirimlerim/{id}/okundu` |
| `LiveEndpoints.notificationsRead` | `/api/v1/bildirimlerim/okundu` |
| `LiveEndpoints.deviceToken` | `/api/v1/cihazlar/token` |
| `LiveEndpoints.facilitiesNearby` | `/api/v1/tesisler/yakinimda` |
