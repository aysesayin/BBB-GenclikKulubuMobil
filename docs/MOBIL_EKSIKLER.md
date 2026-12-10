# Mobil Uygulama — Eksikler Listesi (7 Ara 2026)

Karşılaştırma: mobil `main` çalışma ağacı ↔ web backend `bbb-bbbgenclikkulubu` **v0.44.0**. Kaynak: controller kodu,
DTO kayıtları, `LiveEndpoints`, `lib/data/services/live/**` ve web sitesinin (`panel/site`) çağrıları. İlk sürüm
30 Kas 2026'da v0.41.5 ile çıkarıldı; numaralar o listeyle aynı.

**Özet:** Web sitesinin kullandığı 94 vatandaş ucunun 87'si mobilde bağlı (30 Kas: 41/74). A listesinin tamamı ve
B listesinin çoğu kapandı; BU'AN, Puanlarım, hediye pazarı, Fırsatlar ve merkeze geliş de canlıya bağlandı. Uç bazında
ayrıntı `WEB_MOBIL_API_ESLEME.md`'de.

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
| A5 | Program ve etkinlik görselleri gösterilmiyordu | ⚠️ detayda kapak ve vitrin görselleri (`medya/{id}/icerik`) var; liste kartları tasarım gereği ikonlu, `kapakMedyaId` okunmuyor |

Ödeme de değişti: kart formu uygulamada, 3D doğrulama WebView'de; taksit yok, ödeme ekranında ekran görüntüsü engelli.

## B. Backend hazır, mobilde ekran ya da akış yok

| # | Özellik | Durum |
|---|---|---|
| B1 | Destek talebi detayı ve yanıt | ✅ destek yazışması (`ticket/{id}`, `ticket/{id}/mesaj`) |
| B2 | Bekleme listesi teklifleri | ✅ yer teklifi kabul / red |
| B3 | İade talebi | ✅ başvuru detayında iade tutarı, talep ve durum |
| B4 | Telafi dersi | ✅ talep, talepler, geri çekme |
| B5 | Kayıt öncesi denetim | ✅ `rezervasyon/on-denetim`: engel, uyarılar, uygunluk nedenleri |
| B6 | Kayıttaki başvuru ve onaylar | ⚠️ onaylar başvuru detayında (`kayitlarim/{id}/onaylar`). **Açık:** gönderilen formu görme/düzeltme (`GET/PUT kayitlarim/{id}/basvuru`), sepet kaleminin formu ve onayları (`rezervasyon/kalem/{id}/basvuru`, `…/onaylar`) |
| B7 | Katılım ve devamsızlık geçmişi | ✅ başvuru detayında yoklama ve kalan hak |
| B8 | Anketler | ✅ Anketler ekranı; BU'AN anket görevi oraya yönlendiriyor |
| B9 | Değerlendirme ve yorum | ⚠️ değerlendirme formu, hak denetimi, Profil › Değerlendirmelerim var. **Açık:** başkalarının yorumları (`degerlendirme/{tip}/{id}`), beğen, bildir, `ortPuan` |
| B10 | Oturum yönetimi | ✅ Profil › Aktif oturumlar (tek tek ya da diğerlerini kapat) |
| B11 | KVKK onay durumu (`profil/onaylar`) | ◻️ açık |
| B12 | Öğrencilik yenileme (`profil/ogrencilik-yenile`, çocuk için de) | ◻️ açık; `LiveEndpoints`'te de yok |
| B13 | Çocuklar: Bursa Hesabı'ndan yenile, uygulamadan ekle ve kaldır | ✅ `cocuklar/yenile`; ekleme `POST auth/bursa-hesap/cocuklar` (veli beyanı kutusu), kaldırma `DELETE auth/bursa-hesap/cocuklar/{id}` (ikisi de `Idempotency-Key`). Form `auth/bursa-hesap/islemler` durumuna göre: açık / "yeniden giriş" (uygulama içi pencere, oturum kapanmaz) / "Yakında". Bursa Hesabı'na bağlantı yok |
| B14 | Belgelerim | ⚠️ liste var. **Açık:** belgeyi açma/indirme (`dosya/{id}`) |
| B15 | Karne (`karnem`) | ◻️ açık |
| B16 | CMS sayfaları ve haberler | ⚠️ `icerik/sayfa/{slug}` (SSS, yasal metinler) bağlı. **Açık:** `icerik/haberler`, `icerik/menu/{konum}` |
| B17 | Fiyat hesaplama (`fiyat/hesapla`) | ◻️ açık |
| B18 | Hesap devri (`hesap-devir/*`) | ◻️ açık; `LiveEndpoints`'te de yok |
| B24 | Telefon ve e-posta değişimi (`auth/bursa-hesap/profil/telefon/degisim*`, `…/eposta/degisim*`) | ✅ Ayarlar › Telefon / E-posta: kodlar uygulamada girilir (iki adımlı doğrulama açıksa uygulama kodu da), `islemler.profilDuzenleme` durumuna göre açık / "yeniden giriş" / "Yakında". Şifre değişiminin ucu yok: satır "Yakında" |
| B25 | Niteliklerim (`auth/bursa-hesap/nitelik-basvurulari`: öğrenci, engelli vb. başvurusu ve belgesi) | ◻️ açık; sitede Hesabım › Niteliklerim var, mobil tasarımda ekranı yok |
| B26 | Girişte `invalid_scope` kurtarması (`auth/bursa-hesap/scope-reddi`) | ◻️ açık; merkez scope'u reddederse giriş hata verir, kişi yeniden dener |

**Öncelik 4 (gerekmeyebilir):** `programlar/{id}/dersler`, `tesisler/{id}/hizmetler`, `egitmenler/{id}`, `takvim`,
`icerik/kategoriler`, `tema`, `diller`, `aktif-dil/*`, `captcha/*`, `profil/giris-baglantilari`, `profil/yetkilerim`,
`auth/giris-yontemleri`, `auth/cikis`. `programlar/slug/{slug}` bağlandı (slug'lı bağlantılar).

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
| BU'AN lig, rozetler, izle-kazan, bilgi yarışması, fotoğraf bildirimi; hikâyeler | ◻️ backend'de yok, canlıda gizli |
| Oyunlar (Günün Kelimesi, Nerede Bu?, Bursa Bilgi Yarışması, Hafıza Kartları) | ✅ cihazda oynanır (`LiveGamesService`); Nerede Bu? turları `tesisler`'den. **Puan web değişmeden:** panelde BU'AN › Görevler'de kodu `oyun-gunun-kelimesi`, `oyun-nerede-bu`, `oyun-bursa-bilgi`, `oyun-hafiza` olan **BEYAN** görevi (onay gerekmez, metin gerekmez, yüzey UYGULAMA, ör. günde 1) açılınca oyun kartında tutar görünür, oyun başarıyla bitince `buan/gorevler/{kod}/tamamla {metin: özet}` çağrılır; görev yoksa oyun puansız. Sonuç sunucuda doğrulanmaz, kötüye kullanım görevin dönem hakkı/tavanıyla sınırlı. Turnuva yok |

## C. Altyapı eksikleri — mobilde

| # | Eksik | Durum |
|---|---|---|
| C1 | Push bildirimi | ◻️ `firebase_messaging` yok; backend'de de `cihazlar/token` yok (D2) |
| C2 | Alt sekmelerin çoğu "Çok yakında" | ✅ Fırsatlar, Kart ve BU'AN canlı; yalnız backend'de karşılığı olmayan alt ekranlar gizli |
| C3 | Analytics bağlı değil | ◻️ `analytics_service.dart` `TODO`: Firebase proje dosyaları yok, yayın öncesi karar gerekiyor |
| C4 | `live_endpoints.dart` başlığı v0.32.2'ye göre | ◻️ başlık yorumu eski; güncel uç listesi `WEB_MOBIL_API_ESLEME.md` |

## D. Backend'i bekleyen — mobil hazır, uç gelince kendiliğinden çalışır

| # | Eksik | Mobilde şu anki davranış |
|---|---|---|
| D1 | `POST bildirimlerim/{id}/okundu`, `POST bildirimlerim/okundu` | "Okundu" bilgisi yalnızca cihazda tutuluyor |
| D2 | `POST/DELETE cihazlar/token` | Push yok (C1) |
| D3 | `BildirimOzeti.hedefTipi` / `hedefId` | Bildirime dokununca ilgili ekrana gidilmiyor |
| D4 | `GET tesisler/yakinimda` | Mesafe telefonda hesaplanıyor (`TesisOzetDto` `enlem`/`boylam`) |
| D5 | `DELETE rezervasyon`; `SepetDto.rezervasyonBitis` / `sunucuZamani` | Kalemler tek tek siliniyor (404 = eşlik grubuyla birlikte silinmiş); bitiş yer-tut yanıtından, sunucu saati HTTP `Date` başlığından |
| D6 | `ProgramDetayDto.basvuruDurumu` | Etkinlikte "başvurdun" durumu boş görünüyor |
| D7 | Mobil giriş kanalı (yalnız BU'AN adım / uygulama girişi için): `HESAP_MOBIL_GIRIS_ENABLED=true` (`MerkeziKimlik:MobilRedirectUri`), hesap client'ına `…/uygulama/giris-donus` `redirect_uri`'si. AASA / assetlinks gerekmez (giriş uygulama içi pencerede, 8 Ara 2026) | Mobil, `mobil_kapali` alınca site kanalına düşüyor; bu durumda BU'AN adım ve uygulama girişi 403 verir. Ayrıntı `BACKEND_EKIBI_TALEPLER.md` |
| D8 | Profil sayaçları | 0 gösteriliyor |
| D9 | Onay sürerken gelen kalem silme ve süre temizliği onaylamayla sıralanmıyor (`SepetServisi.KalemCikar` ve `SuresiDolanRezervasyonlariTemizle` kişi kilidini almıyor; sepetin CHECKOUT durumu işlem bitince yazılıyor) — koddan okundu, testle doğrulanmadı | Mobil süre dolunca ve ödeme sürerken yeri silmiyor, ödeme sürerken Satın al ekranından çıkılamıyor; etkinlik başvurusunda onayın sonucu belirsizse (zaman aşımı, 5xx) kalemi silmiyor ve her denemede yeni Idempotency-Key gönderiyor (yarıda kesilen onayın kaydı yeniden denemeyi 409 ile kilitlemesin). Açık sitede, sonraki seçimin eski kalemi temizlemesinde ve sunucu temizliğinde duruyor: onay çoğunlukla 500 ile düşer, çok dar bir zamanlamada aynı yer iki kişiye satılabilir |
| D10 | Veli eşliğinde kupon yalnız velinin kalemine uygulanıyor (`SepetServisi.EslikGrubunuIsle`); velinin kalemi ücretsizse kod uyarısız düşüyor | Kupon önizlemesi velinin kalemiyle yapılıyor, veli ücretsizse kupon satırı gizli. Sunucu kuponu çocuğun kaydına uygularsa önizleme kalemi (`couponItem`) de çocuğa döner |

## E. Yayından önce el ile yapılacaklar

- **Apple Developer:** App ID'ye HealthKit yetkisi, yeni provisioning profili (entitlements dosyada hazır).
- **Play Console:** Health Connect adım okuma beyanı (manifest'te izin ve gerekçe ekranı hazır; `minSdk` 26).
- **Canlı sınama yapılmadı:** ödeme (banka test ortamı backend'de bekliyor), mobil giriş kanalı (D7), adım, QR ile
  merkeze geliş ve hediye alımı gerçek sunucuda ve cihazda denenmedi. iOS derlemesi alınmadı; Android debug APK derlendi.

## Önerilen iş sırası (mobil)

1. **D7** backend ayarları gelince mobil giriş kanalını ve BU'AN adım / uygulama girişini cihazda sına.
2. **E** maddeleri ve cihazda uçtan uca ödeme denemesi.
3. **B6:** gönderilen başvuru formunu görme ve düzeltme.
4. **B14:** belge açma/indirme. **B11:** KVKK onay durumu.
5. **B9:** başkalarının yorumları ve ortalama puan.
6. **B12, B15, B17, B18** ve **C1** (push, backend D2 ile birlikte).
8. **B25:** Niteliklerim için ekran tasarımı gelince `nitelik-basvurulari` uçları bağlanır. **B26:** giriş kurtarması.
