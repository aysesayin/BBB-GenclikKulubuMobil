# Backend Ekibine Talep Listesi — Mobil Canlı API Entegrasyonu (26 Kas 2026)

Paylaşılabilir sürüm: https://claude.ai/artifact/P86ThXFYF2JLTR3LRkfye8 — uç bazlı eşleme: `CANLI_API_ESLEME.md`.

Mobil uygulama `BACKEND=live` ile genclik.bursa.bel.tr'ye bağlandı; kod tamam, cihazda uçtan uca deneme 1. öncelik
maddeleri gelmeden yapılamıyor.

## Öncelik 1 — girişi ve testi mümkün kılanlar

| # | Talep | Neden | Mobildeki geçici durum |
|---|---|---|---|
| 1.1 | `/.well-known/assetlinks.json` (Android) ve `/.well-known/apple-app-site-association` (iOS) yayını | OIDC dönüşü `/giris/donus` sabit; uygulama App Link ile yakalıyor | Manifest/entitlements hazır |
| 1.2 | Alternatif: ikinci `redirect_uri` (özel şema `genclikkulubu://giris/donus`) | Özel şema test sürümünde daha güvenilir | 1.1 yeterliyse gerekmez |
| 1.3 | POS dönüşü `https://genclik.bursa.bel.tr/odeme/donus` kabulü ya da `odeme/{id}/durum` yoklamasının yeterli olduğunun teyidi | Mobil ödemeyi dış tarayıcıda açıyor | 3 sn / 5 dk yoklama |
| 1.4 | Test ortamına demo veri (koordinatlı tesis, ETKİNLİK + kurs programı, dönem, duyuru, anasayfa blokları, vatandaş test hesabı) | Listeler 0 kayıt | Boş durum ekranları |
| 1.5 | Test ortamında CORS (localhost, GitHub Pages) | Web test sürümü bağlanamıyor | Yalnız cihaz |

Mobil ekipten gidecekler: Android paket adı + imza SHA-256, iOS Team ID + bundle id, test cihazları.

## Öncelik 2 — küçük uç ve alan eklemeleri

| # | Modül | Talep | Geçici çözüm |
|---|---|---|---|
| 2.1 | Bildirim | okundu uçları (tekil + toplu); `BildirimOzeti`'ne `hedefTipi/hedefId` | okundu cihazda; hedef yok |
| 2.2 | Bildirim | `POST cihazlar/token {platform, token}` (FCM/APNs) | push yok |
| 2.3 | Kayıt | `SepetDto`'ya `rezervasyonBitis`, `sunucuZamani` | bitiş tahmini |
| 2.4 | Kayıt | `POST rezervasyon` gövdesinde `seansId` | seans gönderilmiyor |
| 2.5 | Kayıt | `DELETE rezervasyon` | kalem kalem silme |
| 2.6 | Kayıt | bekleme listesine katılma ucu ya da `beklemeSirasi` ile yetinildiğinin teyidi | `joinWaitlist` kapalı |
| 2.7 | Kayıt | `ProgramOzetDto`: `kategoriId`, `kategoriTipi`, `sporDaliSlug`; `KayitDto`: iade tutarı; `programlar/{id}`: `basvuruDurumu` | ada göre eşleme; ayrı iade çağrısı |
| 2.8 | Tesisler | `enlem/boylam`, çalışma saatleri, ilçe, açık/kapalı; `tesisler/yakinimda` | istemci haversine |
| 2.9 | İçerik | medya URL sözleşmesi (`/depo/`); birleşik arama; popüler aramalar | kapak boş; iki uç birleştirme |
| 2.10 | Ödeme | `GET indirim/tanimlar`; belge bağının (`varlikId=hakId`) panelde görünürlüğü | ilk başvuru mobilden yapılamıyor |
| 2.11 | Kimlik | profil sayaçları; Bursa Hesabı derin bağlantıları | yalnız `kayitSayisi` |
| 2.12 | Destek | ticket türü alanı / sabit kategori kodları; SSS ucu | tür addan tahmin |
| 2.13 | Ayarlar | rezervasyon süresi ve takvim penceresi vatandaşa açık ayar ucunda | 5 dk, ±3 gün sabit |

## Öncelik 3 — yeni modüller

| # | Modül | Öneri |
|---|---|---|
| 3.1 | BUAN / puan | hesap.bursa.bel.tr puan API'sine mobil erişim ya da Gençlik Kulübü vekil uçları; görev/ödül/lig yeni modül (sözleşme `assets/mock/buan.*.json`, örnek `backend/src/.../Features/Buan`) |
| 3.2 | Fırsatlar | partner kodu/PNR/QR, stok, yaş uygunluğu (sözleşme `assets/mock/opportunities*.json`) |
| 3.3 | Üye kartı | `GET profil/kart`, `GET profil/kart/token` (30 sn dönen QR + günlük PIN) + doğrulama ucu |
| 3.4 | Harita | `GET harita/pinler?katman&bbox` |
| 3.5 | Hikâyeler | CMS hikâye tipi + `icerik/hikayeler`, `goruldu` |
| 3.6 | Fotoğraf raporu | `POST raporlar` (multipart), `GET raporlar/benim` |
| 3.7 | Anket / fikir | canlı uçlar var; mobil ekran ekler |

## Teyit edilecek varsayımlar

Havuz = branşı "yüz" içeren tesis; tenis = `sporDali=tenis`; yüzme beyanı `YUZME_BILEN`; yaş kuralları sabit;
rezervasyon 5 dk, takvim ±3 gün; onayla yanıtı `TAMAMLANDI`/`KONTENJAN_DOLDU` yorumu; `odeme/baslat` → `redirectUrl`;
etkinlik = `ETKINLIK` kategorili program, başvuru = rezervasyon + onay (beyan/onay toplanmıyor → 422 gösterilir);
tesis kimliği slug; bildirim kategorisi `olayKodu`'ndan; tercihler kanal ↔ kategori; belge `varlikTipi/varlikId`;
destek türü kategori adından; çocuklar girişte eşitlenir; `kayitSayisi` = katılım; token 15 dk, 45 sn önce yenileme.

## Teslim sırası

1. 1.1 + 1.4 (backend) ← mobil paket/imza bilgileri.
2. Ortak cihaz testi: giriş → profil → katalog → sepet → ödeme (test POS) → başvurular → bildirim → destek.
3. 2. grup uçları CHANGELOG ile çıktıkça mobil geçici çözümü kaldırır, fikstürleri gerçek yanıtla günceller.
4. Varsayım listesi işaretlenir.
5. 3. grup için tasarım toplantısı; BUAN puan kaynağı kararı ilk.
