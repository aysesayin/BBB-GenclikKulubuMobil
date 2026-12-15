# Backend Ekibine Talep Listesi — Mobil Canlı API Entegrasyonu (15 Ara 2026)

Paylaşılabilir sürüm (26 Kas, bu belgeden eski): https://claude.ai/artifact/P86ThXFYF2JLTR3LRkfye8 — uç bazlı eşleme:
`WEB_MOBIL_API_ESLEME.md`, çağrı ayrıntısı: `CANLI_API_ESLEME.md`.

Mobil uygulama varsayılan olarak genclik.bursa.bel.tr'ye bağlanır; web sitesinin kullandığı vatandaş uçlarının hepsi
mobilde bağlı. Aşağıda yalnız açık talepler var.

## Canlıya geçiş — acil (canlı sayımlar 1 Ara 2026)

Mobil uygulama canlıya hazır; aşağıdakiler olmadan uygulama **boş** görünür, zorunlu güncelleme çalışmaz ve BU'AN
adım / uygulama girişi görevleri açılmaz.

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

### C. Teyit
- `MerkeziKimlik:RedirectUri` = `https://genclik.bursa.bel.tr/giris/donus` (mobil kanal kapalıyken giriş bu adrese
  döner; uygulama penceresi gidişi yakalar, sayfa açılmaz).
- **Mobil kanal (BU'AN adım / uygulama girişi için):** uygulama `baslat {mobil:true}` gönderiyor. Açılması için üçü
  birlikte: `HESAP_MOBIL_GIRIS_ENABLED=true` (`MerkeziKimlik__MobilRedirectUri=https://genclik.bursa.bel.tr/uygulama/giris-donus`);
  hesap.bursa.bel.tr'de `bursa:genclik-kulubu` client'ının `redirect_uri` listesine aynı adres. AASA / assetlinks
  gerekmez (dönüş uygulama penceresinde yakalanır). Adres boşken sunucu 422 `merkezi_kimlik.mobil_kapali` döner,
  uygulama sitenin kanalıyla giriş yapar (oturum açılır, BU'AN mobil uçları 403).
- Üretim alanı `genclik.bursa.bel.tr` mi kalacak? Değişecekse mobil derleme ayarı (`LIVE_SITE`) ve sunucu
  yönlendirme adresleri birlikte değişir.

## Mobil entegrasyonda kaynakta görülen sorunlar (2 Ara; 15 Ara'da web main `bfc56eea7` ile yeniden okundu)

Sunucu kaynağı (bbbgenclikklulubu-web, ana dal) okunarak bulundu; **denenmedi**. Doğrulanıp gerekirse düzeltilmeli.

| # | Konu | Bulgu | Etki |
|---|---|---|---|
| K5 | Çocuk eşitleme | `auth/bursa-hesap/cocuklar/yenile` geçici `merkezi_kimlik.ulasilamiyor` hatasında da saklı Bursa Hesabı jetonunu siliyor | Sonraki tüm denemeler `yeniden_giris` döner; kullanıcı yeniden giriş yapana dek eşitleme olmaz |
| K6 | Anket gönderimi | Şablondaki `GonderimGecikmesiSaat` uygulanmıyor; anket oluşunca bildirim oluşturulmuyor | Anket program bitişinden sonraki ilk saatlik çalışmada çıkar; kişi haberdar edilmez (mobil profil rozetiyle gösteriyor) |
| K7 | Bildirim tercihi | `hatirlatmaSaat` hiçbir gönderimde kullanılmıyor | Ayar etkisiz (mobil bu yüzden göstermiyor) |
| K8 | Destek talebi ekleri | Talebe `dosya/yukle (TICKET)` ile ek yüklenebiliyor ama vatandaşa listelenmiyor (`BelgeOzeti` varlık alanı taşımıyor) | Kişi eklediği dosyayı talepte göremiyor |

## Öncelik 1 — girişi ve testi mümkün kılanlar

| # | Talep | Neden | Mobildeki geçici durum |
|---|---|---|---|
| 1.3 | Kartlı ödemenin mobil teyidi: `Odeme:DonusKokenleri` site kökünü içermeli (mobil `redirectUri` = `{site}/odeme/donus`); PCI DSS SAQ D kapsamına mobil uygulama da girer (kart verisi uygulamadan API'ye gider) | Kart formu uygulamada (site `OdemeKartFormu` ile aynı sözleşme); 3D Secure sitenin `/odeme/3d/{no}` ara sayfasıyla uygulama içi web görünümünde, banka dönüşü sitenin `/odeme/donus/{no}` rotasından API'ye | Tek çekim (`taksitSayisi: 1`), sonuç `odeme/{id}/durum` yoklaması; ekran görüntüsü engelli |
| 1.4 | Test ortamına demo veri (koordinatlı tesis, ETKİNLİK + kurs programı, dönem, duyuru, anasayfa blokları, vatandaş test hesabı) | Listeler 0 kayıt | Boş durum ekranları |
| 1.5 | Test ortamında CORS (localhost, GitHub Pages) | Web test sürümü bağlanamıyor | Yalnız cihaz |

## Öncelik 2 — küçük uç ve alan eklemeleri

| # | Modül | Talep | Geçici çözüm |
|---|---|---|---|
| 2.2 | Bildirim | push gönderiminin yayını ve `.env` FCM ayarı (`cihazlar/token` backend'de var, mobil bağlı); `data` `{bildirimId, olayKodu, hedefBaglanti}`, sözleşme backend `docs/entegrasyon/mobil-bildirim.md` §7. FCM ayarı boşken PUSH kopyaları "provider yok" ile düşebilir | push gitmiyor |
| 2.3 | Kayıt | `SepetDto`'ya `rezervasyonBitis`, `sunucuZamani` | bitiş yer-tut yanıtından, saat HTTP `Date` başlığından |
| 2.7 | Kayıt | `ProgramOzetDto`: `kategoriId`, `kategoriTipi` | ada göre eşleme |
| 2.8 | Tesisler | çalışma saatleri, ilçe, açık/kapalı | ilçe adresten; saat yok |
| 2.10 | Ödeme | indirim belgesi bağının (`varlikId=hakId`) panelde görünürlüğü | — |
| 2.12 | Destek | ticket türü alanı / sabit kategori kodları | tür addan tahmin |
| 2.13 | Ayarlar | rezervasyon süresi ve takvim penceresi vatandaşa açık ayar ucunda | 5 dk, ±3 gün sabit |

## Öncelik 3 — yeni modüller

| # | Modül | Öneri |
|---|---|---|
| 3.1 | BUAN / puan | Kalan: cüzdan bakiyesi ve hareketleri için ayrı uç (bugün pazar açıkken `hediye-bakiyem` + `puan-hareketlerim`); üretimde puan yazımının açık olduğunun teyidi (`buan.puan_kapali` dönmemeli); Cevapla / Fikrin ile / Çek Kazan uçlarının (web main `016e02d53`) sunucuya kurulması. Seviye, seri, Pazar, Lig, Rozetler, İzle / Adım / Davet ve BU'AN bildirimleri karşılandı |
| 3.2 | Fırsatlar | Kalan: fırsat favorisi (mobil cihazda tutuyor), `FirsatOzeti`'nde şube `enlem/boylam`'ı (harita fırsat katmanı bugün her fırsat için ayrı istek), fırsat bildirimleri (yeni fırsat, kodun süresi doluyor). Arama `arama` içindeki `firsat` grubuyla çözüldü |

## Teyit edilecek varsayımlar

Havuz = branşı "yüz" içeren tesis; tenis = `sporDali=tenis`; yüzme beyanı `YUZME_BILEN`; yaş kuralları sabit;
rezervasyon 5 dk, takvim ±3 gün; onayla yanıtı `TAMAMLANDI`/`KONTENJAN_DOLDU` yorumu; `odeme/baslat` → `yonlendirme` (FORM/HTML: site ara sayfası, YONLENDIR: `redirectUrl`);
etkinlik = `ETKINLIK` kategorili program, başvuru = rezervasyon + onay (beyan, form yanıtı ve onay metni kabulleri yer tutmada gider; bakiye ve kupon kullanılmaz);
tesis kimliği slug; bildirim kategorisi `olayKodu`'ndan; tercihler kanal ↔ kategori; belge `varlikTipi/varlikId`;
destek türü kategori adından; indirim belgesi `varlikId=hakId` ile bağlanır; çocuklar girişte eşitlenir; `kayitSayisi`
= katılım; hesap silme destek kaydıyla istenir; token 15 dk, 45 sn önce yenileme.

## Teslim sırası

1. A2, C (mobil kanal) ve 1.3 (backend).
2. Ortak cihaz testi: giriş → profil → katalog → Satın al → ödeme (test POS) → başvurular → bildirim → destek.
3. 2. grup uçları CHANGELOG ile çıktıkça mobil geçici çözümü kaldırır, fikstürleri gerçek yanıtla günceller.
4. Varsayım listesi işaretlenir.
5. Kalan 3. grup (cüzdan, fırsat favorisi ve şube koordinatı) için tasarım toplantısı.
