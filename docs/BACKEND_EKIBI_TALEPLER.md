# Backend Ekibine Talep Listesi — Mobil Canlı API Entegrasyonu (26 Kas 2026)

Paylaşılabilir sürüm: https://claude.ai/artifact/P86ThXFYF2JLTR3LRkfye8 — uç bazlı eşleme: `CANLI_API_ESLEME.md`.

Mobil uygulama `BACKEND=live` ile genclik.bursa.bel.tr'ye bağlandı; kod tamam, cihazda uçtan uca deneme 1. öncelik
maddeleri gelmeden yapılamıyor.

## Canlıya geçiş — acil (son kontrol 1 Ara 2026, backend v0.41.5)

Mobil uygulama canlıya hazır; aşağıdakiler olmadan **kimse giriş yapamaz** ya da uygulama **boş** görünür.

### A. App Link dosyaları (giriş ve ödeme dönüşü) — hazır dosyalar ekte
Dosyalar mobil depoda hazır: `docs/canliya-gecis/well-known/`. Web deposunda vatandaş sitesinin `public` klasörüne
kopyalanması yeterli:

| Hazır dosya (mobil depo) | Web deposunda yeri | Yayın adresi |
|---|---|---|
| `docs/canliya-gecis/well-known/assetlinks.json` | `panel/site/public/.well-known/assetlinks.json` | `https://genclik.bursa.bel.tr/.well-known/assetlinks.json` |
| `docs/canliya-gecis/well-known/apple-app-site-association` | `panel/site/public/.well-known/apple-app-site-association` (uzantısız) | `https://genclik.bursa.bel.tr/.well-known/apple-app-site-association` |

- `assetlinks.json` içinde mobilin yükleme anahtarı SHA-256'sı var. Google Play uygulama imzalama açıldığında Play
  Console → Kurulum → Uygulama imzalama sayfasındaki **ikinci SHA-256** de `sha256_cert_fingerprints` listesine eklenmeli
  (mobil ekip iletecek).
- `apple-app-site-association` içindeki `TEAMID` → Apple Developer ekip numarası (10 karakter; mobil ekip iletecek).
- Uzantısız dosya `application/json` ile sunulmalı. `panel/site/nuxt.config.ts` içine:
  ```ts
  routeRules: {
    '/.well-known/apple-app-site-association': { headers: { 'content-type': 'application/json' } },
  },
  ```
- Doğrulama: iki adres tarayıcıda JSON göstermeli (1 Ara 2026'da ikisi de hâlâ 404). Android doğrulaması:
  `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://genclik.bursa.bel.tr&relation=delegate_permission/common.handle_all_urls`

### A2. Mobil sürüm dosyası (zorunlu güncelleme ve bakım) — hazır dosya ekte
| Hazır dosya (mobil depo) | Web deposunda yeri | Yayın adresi |
|---|---|---|
| `docs/canliya-gecis/mobil/surum.json` | `panel/site/public/mobil/surum.json` | `https://genclik.bursa.bel.tr/mobil/surum.json` |

- Uygulama açılışta bu dosyayı okur: `enDusukSurum` altındaki sürümler "Yeni sürüm hazır" ekranında kalır (mağaza
  düğmesiyle), `bakimda: true` iken herkes bakım ekranını görür (`bakimMesaji` boşsa genel metin).
- `magaza.ios`: App Store'da uygulama oluşunca `https://apps.apple.com/...` adresi yazılır (boşken iOS'ta düğme çıkmaz).
- Dosya yoksa ya da okunamazsa uygulama normal açılır; yayın acil değil ama ilk sürümden önce yapılmalı (sonradan
  zorlamak için dosyanın yerinde olması gerekir).

### B. Yönetim panelinden içerik (1 Ara 2026)
| İçerik | Canlı durum | Neden gerekli |
|---|---|---|
| Onay metinleri: KVKK, AYDINLATMA, GIZLILIK, KAYIT_SARTLARI, SAGLIK_BEYANI | 0 | Mağaza onayı ve KVKK; mobil `onay-metinleri`'nden okuyor. Gizlilik politikası adresi (`/yasal/gizlilik-politikasi`) GIZLILIK metni yayınlanınca açılır; mağaza formunda bu adres verilecek |
| Tesisler (adres + koordinat), dönemler, programlar (kurs + ETKİNLİK) | 3 tesis, 1 program; kayda açık program 0 | Havuz, spor okulu, etkinlik, arama, Keşfet |
| Duyurular / anasayfa blokları | 0 | Keşfet üst alanı |

### B2. Canlıya alınacak uç
- `POST kartim/kod` (dijital üye kartı QR'ı + kısa kod): kaynakta var (`KartimController`, v0.41.5 sonrası), canlıda **404**.
  Mobil hazır: uç yokken Kartım "Çok yakında" gösterir, uç yayınlanınca uygulama güncellemesi gerekmeden açılır.

### C. Teyit
- `MerkeziKimlik:RedirectUri` = `https://genclik.bursa.bel.tr/giris/donus` (mobil App Link bu yolu da dinliyor:
  mobil kanal kapalıyken giriş buradan döner).
- **Mobil kanal (BU'AN adım / uygulama girişi için):** uygulama `baslat {mobil:true}` gönderiyor. Açılması için üçü
  birlikte: `MerkeziKimlik__MobilRedirectUri=https://genclik.bursa.bel.tr/uygulama/giris-donus`; hesap.bursa.bel.tr'de
  `bursa:genclik-kulubu` client'ının `redirect_uri` listesine aynı adres; sitenin AASA'sına `/uygulama/giris-donus*`
  (şablon `docs/canliya-gecis/well-known/`). Adres boşken sunucu 422 `merkezi_kimlik.mobil_kapali` döner, uygulama
  sitenin kanalıyla giriş yapar (oturum açılır, BU'AN mobil uçları 403). AASA güncellenmeden adres açılırsa iPhone'da
  dönüş Safari'de kalır.
- Üretim alanı `genclik.bursa.bel.tr` mi kalacak? Değişecekse mobil derleme ayarı (`LIVE_SITE`) ve bu iki dosya birlikte
  değişir.
- Not: v0.32 dönemindeki yerel çalışma kopyasında duran `rezervasyonBitis` / `DELETE rezervasyon` /
  `tesisler/yakinimda` / `basvuruDurumu` değişiklikleri v0.41.5'te yok; aşağıdaki Öncelik 2 maddeleri hâlâ açık. Mobil
  hepsine hazır, uçlar gelmezse eski davranışla çalışıyor.

## Mobil entegrasyonda kaynakta görülen sorunlar (2 Ara 2026)

Sunucu kaynağı (bbbgenclikklulubu-web, ana dal) okunarak bulundu; **denenmedi**. Doğrulanıp gerekirse düzeltilmeli.

| # | Konu | Bulgu | Etki |
|---|---|---|---|
| K1 | Kupon / bakiye ve ödeme tutarı | Kupon ve bakiye yalnız `rezervasyon/onayla` içinde düşülüyor. `odeme/baslat` tutarı `program.Ucret`ten alıyor (`KayitKoprusu.RezervasyonGetir`), yalnız indirim kurallarını uyguluyor (`OdemeServisi.Baslat`); Odeme modülü Kupon / Bakiye'ye hiç başvurmuyor | Kupon ya da bakiye ücretin bir kısmını karşıladığında sanal POS tam ücreti çekebilir |
| K2 | Bekleme listesi teklifi kabulü | `bekleme-teklifleri/{id}/kabul` kaydı doğrudan ONAYLANDI yapıyor; `odemeDurumu` YOK kalıyor. `odeme/baslat` BEKLEMEDE kayıt istediği için bu kayıt için 404 döner | Ücretli programda ödeme alınmadan kayıt onaylanıyor; sitedeki "Ücretliyse ödemeyi kayıttan tamamla" mesajı sunucu davranışıyla uyuşmuyor |
| K3 | Program belge gereksinimi | `programlar/{id}` yanıtında istenen belge türleri yok; eksik belge yer tutmada yalnız 422 `sepet.uygunsuz` (panel metni) ile anlaşılıyor | Mobil ve site belgeyi ancak hata sonrası istetebiliyor. Talep: program detayına istenen `belgeTipi` listesi |
| K4 | Kategoriye bağlı kupon önizlemesi | `kupon/dogrula` kategori kuponu için `kategoriId` istiyor; `programlar/{id}` (ProgramDetayDto) `kategoriId` vermiyor | Kategori kuponu önizlemede geçersiz görünür (site de aynı) |
| K5 | Çocuk eşitleme | `auth/bursa-hesap/cocuklar/yenile` geçici `merkezi_kimlik.ulasilamiyor` hatasında da saklı Bursa Hesabı jetonunu siliyor | Sonraki tüm denemeler `yeniden_giris` döner; kullanıcı yeniden giriş yapana dek eşitleme olmaz |
| K6 | Anket gönderimi | Şablondaki `GonderimGecikmesiSaat` uygulanmıyor; anket oluşunca bildirim oluşturulmuyor | Anket program bitişinden sonraki ilk saatlik çalışmada çıkar; kişi haberdar edilmez (mobil profil rozetiyle gösteriyor) |
| K7 | Bildirim tercihi | `hatirlatmaSaat` hiçbir gönderimde kullanılmıyor | Ayar etkisiz (mobil bu yüzden göstermiyor) |
| K8 | Destek talebi ekleri | Talebe `dosya/yukle (TICKET)` ile ek yüklenebiliyor ama vatandaşa listelenmiyor (`BelgeOzeti` varlık alanı taşımıyor) | Kişi eklediği dosyayı talepte göremiyor |

## Öncelik 1 — girişi ve testi mümkün kılanlar

| # | Talep | Neden | Mobildeki geçici durum |
|---|---|---|---|
| 1.1 | `/.well-known/assetlinks.json` (Android) ve `/.well-known/apple-app-site-association` (iOS) yayını | OIDC dönüşü `/uygulama/giris-donus` (mobil kanal) ve `/giris/donus`; uygulama App Link ile yakalıyor | Manifest/entitlements hazır |
| 1.2 | Alternatif: ikinci `redirect_uri` (özel şema `genclikkulubu://giris/donus`) | Özel şema test sürümünde daha güvenilir | 1.1 yeterliyse gerekmez |
| 1.3 | Kartlı ödemenin mobil teyidi: `Odeme:DonusKokenleri` site kökünü içermeli (mobil `redirectUri` = `{site}/odeme/donus`); PCI DSS SAQ D kapsamına mobil uygulama da girer (kart verisi uygulamadan API'ye gider) | Kart formu uygulamada (site `OdemeKartFormu` ile aynı sözleşme); 3D Secure sitenin `/odeme/3d/{no}` ara sayfasıyla uygulama içi web görünümünde, banka dönüşü sitenin `/odeme/donus/{no}` rotasından API'ye | Tek çekim (`taksitSayisi: 1`), sonuç `odeme/{id}/durum` yoklaması; ekran görüntüsü engelli |
| 1.4 | Test ortamına demo veri (koordinatlı tesis, ETKİNLİK + kurs programı, dönem, duyuru, anasayfa blokları, vatandaş test hesabı) | Listeler 0 kayıt | Boş durum ekranları |
| 1.5 | Test ortamında CORS (localhost, GitHub Pages) | Web test sürümü bağlanamıyor | Yalnız cihaz |

Mobil ekipten gidecekler: Android paket adı + imza SHA-256, iOS Team ID + bundle id, test cihazları.

## Öncelik 2 — küçük uç ve alan eklemeleri

| # | Modül | Talep | Geçici çözüm |
|---|---|---|---|
| 2.1 | Bildirim | okundu uçları (tekil + toplu); `BildirimOzeti`'ne `hedefTipi/hedefId` | okundu cihazda; hedef yok |
| 2.2 | Bildirim | `POST cihazlar/token {platform, token}` (FCM/APNs) | push yok |
| 2.3 | Kayıt | `SepetDto`'ya `rezervasyonBitis`, `sunucuZamani` | bitiş tahmini |
| 2.4 | Kayıt | ~~`POST rezervasyon` gövdesinde `seansId`~~ **Karşılandı:** backend'de var (SEANS modelinde zorunlu, diğerlerinde 400); mobil SEANS programda yer-tut ve ön denetimde gönderiyor | — |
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
| 3.1 | BUAN / puan | **Kısmen karşılandı (3 Ara 2026):** görevler (`buan/gorevler`, `buan/gorevler/{kod}/tamamla`, `buan/gorevlerim`) mobilde bağlı. Eksik: cüzdan bakiyesi ve hareketleri (hesap.bursa.bel.tr puan API'sine mobil erişim ya da vekil `buan/cuzdan`), seviye / seri, Pazar (ödül listesi + takas), Lig, Rozetler; İzle / Adım / Cevapla / Davet / Çek Kazan görev türleri (şu an yalnız BEYAN ve SANS); BU'AN bildirimleri (puan yüklendi, beyan onaylandı / reddedildi). Üretimde puan yazımının açık olduğu (`buan.puan_kapali` dönmediği) teyit edilmeli |
| 3.2 | Fırsatlar | **Karşılandı (3 Ara 2026):** `firsatlar`, `firsatlar/kategoriler`, `firsatlar/{id}`, `firsatlar/{id}/talep`, `firsatlarim` mobilde bağlı. Eksik: fırsat favorisi (mobil cihazda tutuyor), `FirsatOzeti`'nde en yakın şubenin `enlem/boylam`'ı (harita fırsat katmanı), `arama=` parametresi (mobil ilk sayfayı süzüyor), fırsat bildirimleri (yeni fırsat, kodun süresi doluyor) |
| 3.3 | Üye kartı | `GET profil/kart`, `GET profil/kart/token` (30 sn dönen QR + günlük PIN) + doğrulama ucu |
| 3.4 | Harita | `GET harita/pinler?katman&bbox` |
| 3.5 | Hikâyeler | CMS hikâye tipi + `icerik/hikayeler`, `goruldu` |
| 3.6 | Fotoğraf raporu | `POST raporlar` (multipart), `GET raporlar/benim` |
| 3.7 | Anket / fikir | canlı uçlar var; mobil ekran ekler |

## Teyit edilecek varsayımlar

Havuz = branşı "yüz" içeren tesis; tenis = `sporDali=tenis`; yüzme beyanı `YUZME_BILEN`; yaş kuralları sabit;
rezervasyon 5 dk, takvim ±3 gün; onayla yanıtı `TAMAMLANDI`/`KONTENJAN_DOLDU` yorumu; `odeme/baslat` → `yonlendirme` (FORM/HTML: site ara sayfası, YONLENDIR: `redirectUrl`);
etkinlik = `ETKINLIK` kategorili program, başvuru = rezervasyon + onay (beyan/onay toplanmıyor → 422 gösterilir);
tesis kimliği slug; bildirim kategorisi `olayKodu`'ndan; tercihler kanal ↔ kategori; belge `varlikTipi/varlikId`;
destek türü kategori adından; çocuklar girişte eşitlenir; `kayitSayisi` = katılım; token 15 dk, 45 sn önce yenileme.

## Teslim sırası

1. 1.1 + 1.4 (backend) ← mobil paket/imza bilgileri.
2. Ortak cihaz testi: giriş → profil → katalog → sepet → ödeme (test POS) → başvurular → bildirim → destek.
3. 2. grup uçları CHANGELOG ile çıktıkça mobil geçici çözümü kaldırır, fikstürleri gerçek yanıtla günceller.
4. Varsayım listesi işaretlenir.
5. 3. grup için tasarım toplantısı; BUAN puan kaynağı kararı ilk.
