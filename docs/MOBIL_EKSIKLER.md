# Mobil Uygulama — Eksikler Listesi (15 Ara 2026)

Karşılaştırma: mobil `main` (`17e729a`) ↔ web backend `bbb-bbbgenclikkulubu` **main `bfc56eea7`** (15 Ara 2026). Kaynak: controller kodu,
DTO kayıtları, `LiveEndpoints`, `lib/data/services/live/**` ve web sitesinin (`panel/site`) çağrıları. İlk sürüm
30 Kas 2026'da v0.41.5 ile çıkarıldı; numaralar o listeyle aynı.

**Özet:** Mobile gereken bütün vatandaş uçları bağlı (30 Kas: 41/74, 7 Ara: 89/102; 11 Ara'dan beri eksik yok). B
listesi kapandı, A'da yalnız A5 kısmen; BU'AN, Puanlarım, hediye pazarı, Fırsatlar, merkeze geliş ve uygulamadan
çocuk ekleme de canlıya bağlı. Uç bazında ayrıntı `WEB_MOBIL_API_ESLEME.md`'de.

**14 Ara 2026:** Backend rotaları mobilin çağırdığı yollarla yeniden karşılaştırıldı: bağlanmamış vatandaş ucu
yok (eşleşmeyenlerin hepsi yönetim, rapor, eğitmen ya da sunucu uçları). Web'in 120 commit'lik güncellemesindeki 13 yeni
vatandaş ucu ve değişen sözleşmeler bağlandı: iptal talebi ve geri çekme (proje kararı 0014; iade uçları kalktı), kayıtta istenen belgeler
(karar 0013), kuruma göre onay metinleri (`?programId=`, karar 0015), çocuk eklemede veli onayı (hesap 0005 / ortak
0057), profilde kullanıcı kodu, puan kampanyası hareketleri (ortak 0058), `KAYIT_BELGE_*` ve iptal talebi bildirimleri.
Ayrıntı `WEB_MOBIL_API_ESLEME.md` "14 Ara güncellemesi".

**15 Ara 2026:** Web main'e (`bfc56eea7`, GitHub'a gönderildi) BU'AN Kazan (`016e02d53`) ve ilgi alanları
(`e3899b40f`) birleşti; ikisi de mobilde bağlı, sunucuya kurulmadı. Öteki web commit'leri (`a20fe2044`, `0718a3aca`,
`953a71bf2`, edge WAF `a1e15903b`, `c7a536d00`) yalnız site ve sunucu ayarı; mobilde karşılığı gerekmiyor
(`953a71bf2`'deki "Ödeme durumu alınamadı" hatası mobilde oluşmaz: ödeme izi cihaza yazılmaz, çıkışta API önbelleği
silinir).

**11 Ara 2026:** Tablolardaki bütün vatandaş uçları bağlandı; mobile gerekmeyen 56 uç gerekçesiyle
`WEB_MOBIL_API_ESLEME.md` §3'te. B listesi kapandı (B12 ve B18 canlıda kapalı uçlar).

**10 Ara 2026:** Uygulama Bursa Hesabı'na (hesap.bursa.bel.tr) yalnız giriş ve üyelik için gider. Telefon ve e-posta
değişimi, çocuk ekleme ve kaldırma Gençlik Kulübü API'siyle uygulamanın içinde yapılır (B13, B24); Ayarlar, Çocuk
İşlemleri, hesap silme ve içerik bağlantılarındaki Bursa Hesabı bağlantıları kaldırıldı. Sepet yok: kayıt tek tek alınır,
düğme "Satın al" (yeni kayda başlanınca ve ekrandan ödemeye geçmeden çıkılınca tutulan yer bırakılır).

**Durum:** ✅ kapandı · ⚠️ kısmen · ◻️ açık

---

## A. Hatalı çalışan akışlar (öncelik 1)

| # | Eksik | Durum |
|---|---|---|
| A1 | Sepete eklerken başvuru formu ve onay metinleri gönderilmiyordu | ✅ `POST rezervasyon` gövdesinde `grupId`, `seansId`, `basvuruYanitlari`, `onayKabulleri`, `beyanlar`; katılım şartları ekranı (`programlar/{id}/sartlar`), "Belge yükle", veli kaydı |
| A2 | Grup seçimi yoktu | ✅ program detayındaki gruplar başvuru akışında seçiliyor |
| A3 | Ödemede kupon kodu girilemiyordu | ✅ Satın al ekranında `kupon/dogrula`, onaylamada `kuponKodu` |
| A4 | Bekleme listesine kullanıcıya sormadan düşülüyordu | ✅ `beklemeyeDus` yalnız kullanıcı onayıyla; önce `rezervasyon/on-denetim` |
| A5 | Program ve etkinlik görselleri gösterilmiyordu | ⚠️ detayda kapak ve vitrin görselleri (`medya/{id}/icerik`) var; etkinlik liste kartı da kapağı (`kapakMedyaId`) gösterir, yoksa branşa ya da etkinlik kategorisine göre gömülü fotoğraf (canlıdaki 12 kategorinin hepsinde var), o da yoksa renkli bant |

Ödeme de değişti: kart formu uygulamada, 3D doğrulama WebView'de; taksit yok, ödeme ekranında ekran görüntüsü engelli.

## B. Backend hazır, mobilde ekran ya da akış yok

| # | Özellik | Durum |
|---|---|---|
| B1 | Destek talebi detayı ve yanıt | ✅ destek yazışması (`ticket/{id}`, `ticket/{id}/mesaj`) |
| B2 | Bekleme listesi teklifleri | ✅ yer teklifi kabul / red |
| B3 | İade talebi → iptal talebi | ✅ 14 Ara: `iade/hesapla` ve `iade/talep` backend'den kalktı (karar 0014). Ödemeli kayıtta "İptal et" iptal talebi formunu açar (`kayitlarim/{id}/iptal-talebi`: açıklama, isteğe bağlı belge `varlikTipi=IPTAL_TALEBI`); bekleyen talep geri çekilebilir (`…/iptal-talebi/geri-cek`); sonuç ve iade satırları başvuru detayında |
| B4 | Telafi dersi | ✅ talep, talepler, geri çekme |
| B5 | Kayıt öncesi denetim | ✅ `rezervasyon/on-denetim`: engel, uyarılar, uygunluk nedenleri |
| B6 | Kayıttaki başvuru ve onaylar | ✅ onaylar başvuru detayında (`kayitlarim/{id}/onaylar`); "Başvuru bilgilerin" bölümü ve düzeltme (`GET/PUT kayitlarim/{id}/basvuru`); Satın al ekranında kalemin "Gönderdiklerin"i (`rezervasyon/kalem/{id}/basvuru`, `…/onaylar`) |
| B7 | Katılım ve devamsızlık geçmişi | ✅ başvuru detayında yoklama ve kalan hak |
| B8 | Anketler | ✅ Anketler ekranı; BU'AN anket görevi oraya yönlendiriyor |
| B9 | Değerlendirme ve yorum | ✅ form, hak denetimi, Profil › Değerlendirmelerim; etkinlik ve tesis detayında "Değerlendirmeler" (`degerlendirme/{tip}/{id}`: ortalama, yorumlar), Faydalı (`…/begen`), Bildir (`…/bildir`) |
| B10 | Oturum yönetimi | ✅ Profil › Aktif oturumlar (tek tek ya da diğerlerini kapat) |
| B11 | KVKK onay durumu (`profil/onaylar`) | ✅ Ayarlar › Onaylarım (GET/POST); başvuru formu açılırken bekleyen onay varsa önce Onaylarım, `sepet.onay_eksik` → "Onayları ver". 14 Ara: metinler kuruma göre, başvuru akışında `?programId=` ile istenir (karar 0015) |
| B12 | Öğrencilik yenileme (`profil/ogrencilik-yenile`, çocuk için de) | ✅ gerekmez: uçlar `[YerelVatandasKimligi]`, canlıda (`YalnizMerkeziGiris=true`) 404 `merkezi_kimlik.yerel_kapali`; öğrencilik Niteliklerim'den gelir (B25) |
| B13 | Çocuklar: Bursa Hesabı'ndan yenile, uygulamadan ekle ve kaldır | ✅ `cocuklar/yenile`; ekleme `POST auth/bursa-hesap/cocuklar` (veli beyanı kutusu), kaldırma `DELETE auth/bursa-hesap/cocuklar/{id}` (ikisi de `Idempotency-Key`). Form `auth/bursa-hesap/islemler` durumuna göre: açık / "yeniden giriş" (uygulama içi pencere, oturum kapanmaz) / kapalıyken ekleme kartı çizilmez. Bursa Hesabı'na bağlantı yok. 14 Ara: veli onayı (`auth/bursa-hesap/cocuklar/onay-istegi*`, `…/onay-istekleri*`; hesap 0005): onay isteği, kod gönderme ve doğrulama, bekleyen isteklerin kartı (onayla / reddet) |
| B14 | Belgelerim | ✅ liste + aktif belgeye dokununca telefonun görüntüleyicisinde açılır (`dosya/{id}?goruntule=true`) |
| B15 | Karne (`karnem`) | ✅ Profil › Karnem: puan, kayda etkisi, geçmiş, kurallar |
| B16 | CMS sayfaları ve haberler | ✅ `icerik/haberler` + `icerik/duyurular` + `icerik/kategoriler` (Keşfet bölümü, `/haberler`), `icerik/sayfa/{slug}` (`/icerik/:slug`), SSS `icerik/sss` (Destek ve ekran başına kategori), popup `icerik/popuplar`. `icerik/menu/{konum}` site menüsü, mobile gerekmez |
| B17 | Fiyat hesaplama (`fiyat/hesapla`) | ✅ seans başlığında liste fiyatı |
| B18 | Hesap devri (`hesap-devir/*`) | ✅ gerekmez: denetleyici `[YerelVatandasKimligi]`, canlıda kapalı |
| B19 | Grup uygunluğu (`programlar/{id}/gruplar/uygunluk`) | ✅ program sayfasındaki seans seçiminde uygun olmayan grup soluk, nedeniyle, seçilemez |
| B20 | "Diğer dönemler" (`programlar/{id}/seri`) | ✅ etkinlik detayında bölüm, seans ekranında alt sayfa |
| B21 | Başvuru formu önerileri (`rezervasyon/basvuru-onerileri`: okul, veli adı, veli telefonu) | ✅ form ön doldurması (sitedeki kural) |
| B22 | Ana sayfa bannerları (`icerik/bannerlar`) | ✅ Keşfet'te şerit ve görsel banner; kapatılan banner gizli kalır |
| B23 | Süzgeç listeleri (`tesis-kategorileri`, `yas-gruplari`) | ✅ harita "Yerler" çipleri panelden; program yaş grupları |
| B24 | Telefon ve e-posta değişimi (`auth/bursa-hesap/profil/telefon/degisim*`, `…/eposta/degisim*`) | ✅ Ayarlar › Telefon / E-posta: kodlar uygulamada girilir (iki adımlı doğrulama açıksa uygulama kodu da), `islemler.profilDuzenleme` durumuna göre açık / "yeniden giriş" / kapalıyken yalın bilgi satırı. Şifre değişiminin ucu yok: satır çizilmez |
| B25 | Niteliklerim (`auth/bursa-hesap/nitelik-basvurulari`: öğrenci, engelli vb. başvurusu ve belgesi) | ✅ Profil › Niteliklerim: kişi seçimi (kendisi/çocuk), liste, belgeli başvuru (1–3 PDF/JPG/PNG, en çok 10 MB; PDF 14 Ara'da dosyalardan seçilir), geri çekme; `islemler.nitelikBasvurusu` durumuna göre |
| B26 | Girişte `invalid_scope` kurtarması (`auth/bursa-hesap/scope-reddi`) | ✅ aynı pencerede yeni adresle giriş sürer; ikinci ret 422 `merkezi_kimlik.scope_reddedildi` |
| B27 | Genel arama (`arama`, `arama/populer`, `arama/tiklama`) | ✅ arama ekranı sunucu gruplarıyla, sık arananlar, tıklama sayımı |
| B28 | Kayıt durumu, doluluk, geri sayım (`kayitDurumu`, `doluluk`, `programKayitKodu`; Paket A) | ✅ CTA, sebep kutusu, geri sayım (sıfırda yeniden çekme), kart rozeti, seans hücresi |
| B29 | Bildirim sayacı ve tümünü oku (`bildirimlerim/okunmamis-sayisi`, `…/tumunu-oku`), `duyuruAcik` | ✅ zil rozeti (önde 60 sn), Ayarlar › Program duyuruları |
| B30 | Genel anketler (`anketler/genel`) | ✅ Anketler ekranında program anketleriyle birlikte |
| B31 | İptal önizlemesi (`kayitlarim/{id}/iptal-onizleme`) | ✅ iptal onayında iade/kupon/bakiye/eşlik ayrıntısı |
| B32 | Katalog ayrıntıları (`tesisler/{id}/hizmetler`, `programlar/{id}/dersler`, `egitmenler/{id}`, `takvim`) | ✅ tesis hizmetleri, ders listesi, eğitmen kartı, `/takvim` ekranı |
| B33 | Çocuk ligi (`buan/lig/cocuklar*`) ve puan hareketleri (`puan-hareketlerim`) | ✅ Lig ekranında veli bölümü; `/profil/puan-hareketleri` |
| B34 | Firma paneli (`firma/*`, karar 0010) | ✅ `/firma` (yalnız yetkiliye menüde), dönen QR, günün kullanımları, eski kod, davet (QR okutucudan da) |
| B35 | Giriş bağlantıları (`profil/giris-baglantilari`) | ✅ Ayarlar › Bağlı giriş yöntemleri (+ kaldırma) |
| B36 | Kayıtta istenen belgeler (karar 0013: `rezervasyon/istenen-belgeler?programId=&cocukId=`, `kayitlarim/{id}/belgeler`) | ✅ 14 Ara: başvuru formunda belge yükleme (`varlikTipi=KAYIT`, yer-tut gövdesinde `istenenBelgeler`; boyut sınırını aşan dosya uyarıyla geri çevrilir), daha önce uygun bulunan belge yeniden istenmez; başvuru detayında belge durumu (incelemede / uygun / geri çevrildi) ve geri çevrilen belgeyi yeniden yükleme; `ApplicationStatus.documentReview`. 26 Ara: belge yüklenen ücretli kayıtta ödeme istenmez, sonuç onay yanıtındaki `belgeIncelemede`'den |
| B37 | Kullanıcı kodu (`profil` → `kullaniciKodu`) | ✅ 14 Ara: profil başlığında, kopyalanabilir; 16 Ara: Kartım'da da (kart yüzünde adın altında, üyelik durumu ve katılış yerine; Kart bilgileri'nde iç kimlik `id` yerine) |
| B38 | Sınav sonuçlarım (`sinav-sonuclarim`, `…/{id}`, `…/{id}/rapor`; GK-144) | ✅ 30 Ara: Profil › Sınav Sonuçlarım (liste, kimin sonucu olduğu; velide 18 yaş altı çocukların sonuçları), sonuç ekranı (tür, puan, sıra, not, ek bilgiler, genel açıklama; boş alan çizilmez, "kazandı / kaybetti" yok), "Raporu aç" (5 dakikalık adres her dokunuşta yeniden istenir, saklanmaz). `SINAV_SONUCU_ACIKLANDI` bildirimi (`/hesabim/sinav-sonuclari`) bu ekrana açılır. Çocuk oturumunda açık (uçlar `[CocugaAcik]`) |
| B39 | Ödeme adımında hukuki metin onayı (karar 0016: `onay-metinleri/odeme`, gövdede `onayMetniIdler`; GK-050, GK-048) | ✅ 30 Ara: kart ekranında (program, etkinlik ve aidat ödemesi) her metin için ayrı kutu ve "Oku"; hepsi işaretlenmeden "Öde" kapalı. 422 `odeme.onay_eksik` / `onay.gecersiz_metin` gelince metinler yenilenir, kutular sıfırlanır. Yayında metin yoksa ekran eskisi gibi. **Metinler panelden yayımlanmadan önce bu sürüm mağazada olmalı: göndermeyen eski sürüm ödeme başlatamaz** |
| B40 | İsteğe bağlı izin (`profil/onaylar/istege-bagli`) ve yasal sayfalar (`onay-metinleri/yasal`, `…/yasal/{tip}`); karar 0016 | ◻️ Backend PR 29'da; mobilde ekranı yok. Hiçbir işlemi durdurmaz |

**Mobile gerekmeyen** (gerekçeleri `WEB_MOBIL_API_ESLEME.md` §3): `tema`, `icerik/menu/{konum}`, `aktif-dil/*`, `captcha/*`,
`profil/yetkilerim` (vatandaşta boş), `auth/giris-yontemleri`, `auth/cikis`, yönetim ve sunucu→sunucu uçları.

## BU'AN ve diğer yeni modüller (v0.41.5'ten sonra)

| Özellik | Durum |
|---|---|
| Görevler: otomatik türler (anket, merkeze geliş, etkinlik, davet, adım, uygulama girişi), görsel, günlük/haftalık/aylık tavan, `AYDA_N` | ✅ |
| Puanlarım (`puanlarim`): BU'AN + program tamamlama puanları, bekleyen toplam | ✅ Profil › Puanlarım |
| Merkeze geliş (`tesis-girisi`): QR okut + konum | ✅ |
| Arkadaş daveti (`buan/davet-baglantim`) | ✅ paylaşım bağlantısı |
| Adım (`buan/adim`): HealthKit / Health Connect; uygulama girişi (`buan/uygulama-girisi`); `buan/mobil-durumu` | ✅ mobil kanal token'ı ister (web token'ı 403 → yeniden giriş) |
| Hediye pazarı (`hediyeler*`, `hediye-bakiyem`, `hediyelerim`) | ✅ `hediye-pazari` kapalıyken gizli |
| Fırsatlar (`firsatlar*`, `firsatlarim`) ve dijital kart kodu (`kartim/kod`) | ✅ |
| BU'AN seviye, seri, rozetler ve haftalık lig (`buan/seviye`, `buan/seri`, `buan/rozetler`, `buan/lig`, `buan/lig/katilim`) | ✅ 10 Ara 2026; çocuk ligi (`buan/lig/cocuklar*`, veli) 11 Ara'da bağlandı (B33) |
| BU'AN izle-kazan (`buan/gorevler/{kod}/izleme`, `…/izleme/tamamla`) | ✅ 11 Ara 2026 (VIDEO_IZLE) |
| BU'AN Cevapla Kazan (`…/yarisma*`), Fikrin ile Kazan ve Çek Kazan (`FIKIR`/`FOTOGRAF`, `BUAN_FOTOGRAF` belgesi), anket kazanımı (`buanKazanim`) | ⚠️ mobilde bağlı (`e514b3c`); uçlar web main'de (`016e02d53`, 15 Ara GitHub'a gönderildi), sunucuya kurulmadı. Belge tipi metin olarak gider; main'de `BUAN_FOTOGRAF` 8 oldu (7 `IPTAL_TALEBI`), mobil etkilenmez. Görev yokken ya da uç kapalıyken kart çizilmez, sayfa Kazan'a döner |
| İlgi alanları (`profil/ilgi-alanlari`: GET seçenekler + kodlar, PUT tam liste) | ⚠️ mobilde bağlı (`e514b3c`); uç web main'de (`e3899b40f`, 15 Ara GitHub'a gönderildi), sunucuya kurulmadı; `VatandasIlgiAlanlari` göçü hiçbir veritabanına uygulanmadı. Yayına çıkana kadar mobilde seçim hesaba yazılamaz |
| Puan kampanyası (ortak 0058: `puan-hareketlerim` satırında `kaynak=kampanya` / `kampanya_iptal`) | ✅ 14 Ara: puan hareketlerinde "Puan kampanyası" ve "Kampanya geri alındı" |
| BU'AN cüzdanı (bakiye) | ✅ gerekmez: vatandaş ucu yok (puan Bursa Hesabı cüzdanında); BU'AN'daki sayı `hediye-bakiyem`'den (pazar açıkken), yoksa `puanlarim` toplamından |
| Hikâyeler | ✅ hikâye ucu yok; halkalar `firsatlar`, `programlar?tip=ETKINLIK`, `icerik/haberler` ve `icerik/duyurular`'dan üretilir (`LiveStoryService`) |
| Oyunlar (Günün Turu; Günün Kelimesi, Nerede Bu?, Bursa Yapbozu, Dörtlü Bul, Hangisi Daha Eski?, Kelime Avı, Hedef Sayı, Mini Sudoku, Hızlı Parmak, Hızlı Hesap, 2048, Satranç, Hafıza Kartları) | ✅ cihazda oynanır (`LiveGamesService`); Nerede Bu? turları ve Yapboz fotoğrafları `tesisler`'den (fotoğraf yoksa uygulamadaki çizim); Dörtlü Bul ve Hangisi Daha Eski? uygulamadaki bankalarla (yapı yılları 16 Ara'da kaynaktan doğrulandı). **16 Ara:** Bilgi Yarışması Oyunlar sayfasından kalktı (yolu ve Cevapla Kazan duruyor; uygulamadaki banka, `icerik/bilgi-yarismasi/sorular` doğru şıkkı döndürmez, karar D3). **17 Ara:** Oyunlar sayfası oyun merkezi oldu (Günün Turu vitrini, Kelime · Zekâ · Hız · Bursa süzgeci, çizimli 2 sütun kartlar, "Günlük / Sınırsız", kişisel rekor ve "Yeni" rozeti); çerçeve ve 6 oyunun içi yenilendi; 5 yeni oyun: Kelime Avı, Hedef Sayı, Mini Sudoku (günlük, tura girer) ve Hızlı Parmak, Hızlı Hesap (sınırsız, rekor cihazda `GameRecords`, puansız, turda yok). Günlük seri yerine **Günün Turu**: her gün 8 günlük oyundan sırayla 3'ü, biri bitince sıradaki açılır, tur bitince özet ve tek paylaşım; cihazda tutulur. Tüm oyunlar ortak çerçevede (`widgets/frame`: üst çubuk, ilk açılışta "Nasıl oynanır?", sonuç paneli, titreşim); Hafıza Kartları tam sayfa. **29 Ara:** 2 yeni oyun, ikisi de sınırsız, puansız, turda yok, süren oyun cihazda saklanır: 2048 (kaydırma, ok düğmeleri, klavye) ve Satranç (telefona karşı 3 zorluk ya da aynı telefonda iki kişi; bütün kurallar ve hamle araması uygulamada, paket yok). Panelde ikisi listelenmez: web'deki oyun kataloğunda (`OyunKatalogu.cs`) `2048` ve `satranc` yok, eklenene kadar panelden kapatılamaz. **Puan:** web 10 Ara'da Genel Beyan türünü kaldırınca (`4179f100c`) oyun kuralı açılamıyordu; 16 Ara'da web'e ayrı **Oyun** türü (`OYUN`; onaysız, metinsiz, yalnız uygulamada, kod `oyun-<ad>`) eklendi, uygulama ona bağlandı. Uygulama kodu `oyun-gunun-kelimesi`, `oyun-nerede-bu`, `oyun-bursa-bilgi`, `oyun-hafiza` olan **OYUN** görevini okur (eski **BEYAN** geriye uyum için kabul edilir): kartta tutar ve dönemin hakkı ("Bugün / Bu hafta / Bu ay 1/1 hak", görevin sıklığından); bitişte `buan/gorevler/{kod}/tamamla {metin: özet}` (sunucu özeti yok sayar). Görev yoksa ya da tür kapalıysa oyun puansız. **Karar (17 Ara, 15–16 Ara kararının yerine):** puan tek tek oyunlardan değil **Günün Turu**ndan gelir. Turun 3 oyununun üçü de **doğru (kazanılmış)** biterse günlük tur puanı (OYUN kuralı `oyun-gunun-turu`, günde 1, önerilen 15 BU'AN); bir oyun kaybedilirse o gün tur puanı yok. Pazartesi–pazar 7 günün hepsi hatasızsa hafta bonusu (`oyun-haftalik-tur`, haftada 1, önerilen 95; haftalık tavan 200). Tutarlar panelden okunur, 7/7 eşiği uygulamada; hafta sunucuda da pazartesi başlar (web `GorevDonemi`). Oyunlar sayfasında tur kartı puan satırı ve hafta şeridi, oyun sonunda tur durumu gösterir. Oyun başına `oyun-<ad>` yolu kodda duruyor ama kural açılmamalı. Bilgi Yarışması (puanlı sürümü Cevapla Kazan), Hafıza Kartları ve rekor oyunları puansız. Turnuva yok. **Açık:** web kodu canlıya kurulunca panelde Oyun kartı açılıp iki kural (`oyun-gunun-turu`, `oyun-haftalik-tur`) kurulmalı; o zamana kadar tur puansız. Web belgesi (`docs/entegrasyon/mobil-buan.md` §7, `docs/canliya-cikis.md`) eski karara göre, güncellenmeli |

## C. Altyapı eksikleri — mobilde

| # | Eksik | Durum |
|---|---|---|
| C1 | Push bildirimi | ⚠️ Mobilde kurulu: FCM, token kaydı, dokununca ilgili ekran, uygulama öndeyken şerit, izin kartı, Android kanalları (bkz. [PUSH_BILDIRIM.md](PUSH_BILDIRIM.md)). Firebase projesi `bbb-genclik-kulubu` kuruldu (Android ve iOS ayarı hazır); APNs ve backend'in canlı ayarı bekleniyor (FCM gönderimi web main'de, `25bbd7127`, 13 Ara) |
| C2 | Alt sekmelerin çoğu "Çok yakında" | ✅ 14 Ara (`e514b3c`): uygulamada "Yakında" yok; ucu olmayan ya da hata veren bölüm çizilmez |
| C3 | Analytics ve çökme raporu bağlı değil | ⚠️ 21 Ara: yakalanmamış hatalar canlı pakette kendi sunucumuza bildirilir (`live_crash_reporter.dart` → `POST client-hatalari`, panelde Sistem logları; anonim, üçüncü taraf yok). Sunucu `uygulama: mobil` değerini tanıyana kadar 400 döner, uygulama sessiz geçer. Analytics servisi seçilmedi (`analytics_service.dart`, KVKK kararı) |
| C4 | `live_endpoints.dart` başlığı v0.32.2'ye göre | ✅ 14 Ara: backend main `13548004` ile doğrulandı; uç bazında liste `WEB_MOBIL_API_ESLEME.md` |
| C5 | 300 satır sınırını aşan dosyalar | ⚠️ 14 Ara'da 29 dosyadan 5'i bölündü. 15 Ara (`17e729a`): 25 dosya 300 satırı aşıyor (üretilen dosyalar hariç); yeni gelenler `deal_art_painter.dart` (585) ve `home_banner_carousel.dart` (515). En büyükleri `buan_mappers.dart` (719), `live_buan_tasks_service.dart` (645), `place_mappers.dart` (592), `deal_art_painter.dart` (585), `home_banner_carousel.dart` (515), `card_usage.dart` (488), `live_profile_service.dart` (487), `payment_view.dart` (483) |
| C6 | Tenis akışı web'den ayrıştı | ◻️ web 13 Ara'da tenisi ayrı, sekmesiz bir akışa çevirdi (`/tenis/[tesis]/[program]`, seçilen saat doğrudan kayda); mobilde tenis Spor Okulları içinde sekme. Çalışıyor, görünüm farklı. Tenis kataloğu `sporDali=tenis` slug'ıyla çekiliyor; slug 14 Ara'da web tohumundan (`HizmetBolumleriSeed`) ve sitenin `TENIS_SLUG`'ından doğrulandı. Açık olan yalnız görünüm kararı |

## D. Backend'i bekleyen — mobil hazır, uç gelince kendiliğinden çalışır

| # | Eksik | Mobilde şu anki davranış |
|---|---|---|
| D3 | ~~`BildirimOzeti.hedefTipi` / `hedefId`~~ | ✅ backend `BildirimOzeti.HedefBaglanti` (site içi yol) veriyor; mobil onu ekrana çeviriyor, yoksa eski `hedefTipi/hedefId`, o da yoksa olay kodu (`KAYIT_BELGE_*`, `IPTAL_TALEBI_*` → Başvurularım) |
| D5 | `DELETE rezervasyon`; `SepetDto.rezervasyonBitis` / `sunucuZamani` | `DELETE rezervasyon` istenmiyor (11 Ara: çağrı kaldırıldı); kalemler tek tek siliniyor (404 = eşlik grubuyla birlikte silinmiş); bitiş yer-tut yanıtından, sunucu saati HTTP `Date` başlığından |
| D6 | ~~`ProgramDetayDto.basvuruDurumu`~~ | ✅ 14 Ara: alan backend'de hâlâ yok; mobil durumu `kayitlarim`'dan türetiyor (onaylı, ödeme bekleyen ya da belge incelemede → "başvurdun"; yedek listede → "bekleme listesinde"; iptal sayılmaz). Misafirde istek atılmaz; alan gelirse sunucunun değeri kullanılır |
| D7 | Mobil giriş kanalı (yalnız BU'AN adım / uygulama girişi için): `HESAP_MOBIL_GIRIS_ENABLED=true` (`MerkeziKimlik:MobilRedirectUri`), hesap client'ına `…/uygulama/giris-donus` `redirect_uri`'si. AASA / assetlinks gerekmez (giriş uygulama içi pencerede, 8 Ara 2026) | Mobil, `mobil_kapali` alınca site kanalına düşüyor; bu durumda BU'AN adım ve uygulama girişi 403 verir. Ayrıntı `BACKEND_EKIBI_TALEPLER.md` |
| D8 | ~~Profil sayaçları~~ | ✅ ayrı uç gerekmedi: sayaçlar mevcut uçlardan hesaplanıyor (ödeme bekleyen ← `kayitlarim`, açık anket ← `anket/bekleyenler` + `anketler/genel`, kazanılan ← `puanlarim`, kullanılan fırsat ← `firsatlarim?durum=KULLANILDI`, ilçe sırası ← `buan/lig?kapsam=ILCE`, rozet ← `buan/rozetler`); alınamayan sayaç 0 kalır |
| D9 | Onay sürerken gelen kalem silme ve süre temizliği onaylamayla sıralanmıyor (`SepetServisi.KalemCikar` ve `SuresiDolanRezervasyonlariTemizle` kişi kilidini almıyor; sepetin CHECKOUT durumu işlem bitince yazılıyor) — koddan okundu, testle doğrulanmadı | Mobil süre dolunca ve ödeme sürerken yeri silmiyor, ödeme sürerken Satın al ekranından çıkılamıyor; etkinlik başvurusunda onayın sonucu belirsizse (zaman aşımı, 5xx) kalemi silmiyor ve her denemede yeni Idempotency-Key gönderiyor (yarıda kesilen onayın kaydı yeniden denemeyi 409 ile kilitlemesin). Açık sitede, sonraki seçimin eski kalemi temizlemesinde ve sunucu temizliğinde duruyor: onay çoğunlukla 500 ile düşer, çok dar bir zamanlamada aynı yer iki kişiye satılabilir |
| D10 | Veli eşliğinde kupon yalnız velinin kalemine uygulanıyor (`SepetServisi.EslikGrubunuIsle`); velinin kalemi ücretsizse kod uyarısız düşüyor | Kupon önizlemesi velinin kalemiyle yapılıyor, veli ücretsizse kupon satırı gizli. Sunucu kuponu çocuğun kaydına uygularsa önizleme kalemi (`couponItem`) de çocuğa döner |

## E. Yayından önce el ile yapılacaklar

- **Apple Developer:** App ID'ye HealthKit yetkisi, yeni provisioning profili (entitlements dosyada hazır).
- **Play Console:** Health Connect adım okuma beyanı (manifest'te izin ve gerekçe ekranı hazır; `minSdk` 26).
- **Canlı sınama yapılmadı:** ödeme (banka test ortamı backend'de bekliyor), mobil giriş kanalı (D7), adım, QR ile
  merkeze geliş, hediye alımı, iptal talebi, istenen belgeler ve veli onayı gerçek sunucuda ve cihazda denenmedi. iOS
  derlemesi alınmadı; Android release APK test telefonunda açıldı (14 Ara).

## Önerilen iş sırası (mobil)

1. **D7** backend ayarları gelince mobil giriş kanalını ve BU'AN adım / uygulama girişini cihazda sına.
2. **E** maddeleri ve cihazda uçtan uca ödeme denemesi.
3. **11 ve 14 Ara'da eklenen ekranları cihazda ve canlı sunucuda dene:** arama, SSS, popup, banner, haberler, bildirim
   zili, Onaylarım (kuruma göre metinler), Niteliklerim, Karnem, kayıt durumu ve geri sayım, iptal önizlemesi, iptal
   talebi ve geri çekme, istenen belgeler (formda yükleme, detayda yeniden yükleme), başvuru düzeltme, takvim, çocuk
   ligi, çocuk eklemede veli onayı, puan hareketleri (kampanya satırları), firma paneli (dönen QR ve davet), izle-kazan.
   Hepsi yalnız birim/duman testleriyle sınandı.
4. Web main'deki BU'AN Kazan (`016e02d53`) sunucuya kurulunca Cevapla / Fikrin ile / Çek Kazan'ı; ilgi alanları
   (`e3899b40f`) kurulunca ilgi alanı kaydını canlıda dene (mobil tarafı hazır).
5. **C1** push: APNs anahtarı ve backend FCM ayarı. **C3** analytics kararı; hata bildirimi için sunucuda `mobil` değeri.
6. **C6** tenis: web'deki sekmesiz akışa geçilecekse tasarım kararı.
7. **C5** kalan 25 büyük dosya; her biri kendi alanıyla birlikte ele alınmalı (BU'AN, mekân, kart, ödeme, ana sayfa).
8. Belge seçicide PDF ve dosyalardan seçimi cihazda dene (Android `content://` kopyası, iOS Dosyalar).
