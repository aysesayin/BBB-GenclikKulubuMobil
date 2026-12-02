# Mobil Uygulama — Eksikler Listesi (30 Kas 2026)

Karşılaştırma: mobil `main` (5edc596) ↔ web backend `bbb-bbbgenclikkulubu` **v0.41.5**. Kaynak: controller kodu,
DTO kayıtları, `LiveEndpoints`, `lib/data/services/live/**` ve web sitesinin (`panel/site`) çağrıları.

**Özet:** Backend'de 473 uç var. Bunların 126'sı vatandaşa açık, mobil bunların yaklaşık 41'ini kullanıyor.
v0.32.2'den bu yana vatandaş DTO'larının JSON şekli değişmedi, mevcut uyarlayıcılar geçerli. Eksikler aşağıda
"kimin işi" ayrımıyla listelendi.

---

## A. Hatalı çalışan akışlar — mobilde düzeltilmeli (öncelik 1)

| # | Eksik | Kanıt | Etki | Yapılacak |
|---|---|---|---|---|
| A1 | Sepete eklerken **başvuru formu ve onay metinleri gönderilmiyor** | `live_cart_service.dart:54` yalnız `programId`, `cocukId`, `beyanlar` gönderiyor. `live_event_service.dart:66` yalnız `programId` gönderiyor. Backend `SepeteEkleCommand`: `GrupId`, `BasvuruYanitlari`, `OnayKabulleri` | Form ya da onay isteyen programda kayıt **422** ile düşer | Program detayından form ve onay maddelerini okuyup ekranda topla, `POST rezervasyon` gövdesine ekle (web: `servisler/rezervasyon.ts` `yerTut`) |
| A2 | **Grup seçimi yok** (`grupId`) | Aynı satırlar; `KayitDto.GrupId` ve `GrupAdi` var | Gruplu programlarda kullanıcı grubunu seçemiyor | Program detayındaki grupları göster, seçimi `grupId` ile gönder |
| A3 | **Ödemede kupon kodu girilemiyor** | `rezervasyon/onayla` gövdesi yalnız `beklemeyeDus` ve `bakiyeKullan`. Backend `CheckoutCommand.KuponKodu` alıyor. Web `kupon/dogrula` ile doğrulayıp `kuponKodu` gönderiyor | İndirim kodu mobilde kullanılamıyor | Sepette kod alanı → `POST kupon/dogrula` → onaylamada `kuponKodu` |
| A4 | **Bekleme listesine kullanıcıya sormadan düşülüyor** | Hem sepette hem etkinlikte `beklemeyeDus: true` sabit | Kontenjan doluysa kullanıcıya önceden sorulmadan bekleme listesine yazılıyor; sonuç ancak sonradan gösteriliyor | Kontenjan doluysa kullanıcıya sor ya da önce `rezervasyon/on-denetim` çağır |
| A5 | **Program ve etkinlik görselleri gösterilmiyor** | `ProgramOzetDto.KapakMedyaId` ve `ProgramDetayDto.Medya` geliyor, mobil okumuyor. `medya/{id}/icerik` `LiveEndpoints`'te yok. Web: `servisler/program.ts:76` | Etkinlik ve program kartlarında kapak boş | `LiveEndpoints`'e `media(id)` ekle, kapak adresini `/medya/{id}/icerik` olarak üret |

## B. Backend hazır, mobilde ekran ya da akış yok — mobil geliştirme

Aşağıdaki uçların hepsi canlıda var ve web sitesi bunları kullanıyor. Çoğu `LiveEndpoints`'te tanımlı ama hiçbir
yerde çağrılmıyor.

### Öncelik 2 — kullanıcı işini mobilden bitiremiyor
| # | Özellik | Uçlar | Durum |
|---|---|---|---|
| B1 | **Destek talebi detayı ve yanıt yazma** | `GET ticket/{id}`, `POST ticket/{id}/mesaj` | Talep açılıyor ama personelin yanıtı görülemiyor ve yanıt yazılamıyor |
| B2 | **Bekleme listesi teklifleri** | `GET bekleme-teklifleri`, `POST bekleme-teklifleri/{id}/kabul`, `POST bekleme-teklifleri/{id}/red` | Yer açıldığında gelen süreli teklif mobilden kabul edilemiyor |
| B3 | **İade talebi** | `GET iade/hesapla/{kayitId}`, `POST iade/talep`, `GET iade/taleplerim` | Ekran yok |
| B4 | **Telafi dersi** | `POST telafi/talep`, `GET telafi/taleplerim`, `POST telafi/{id}/iptal` | Ekran yok |
| B5 | **Kayıt öncesi denetim** | `GET rezervasyon/on-denetim` | Mükerrer, çakışan ya da yakın saatli kayıt uyarısı gösterilmiyor |
| B6 | **Kayıttaki başvuru ve onaylar** | `GET/PUT kayitlarim/{id}/basvuru`, `GET kayitlarim/{id}/onaylar`, `GET rezervasyon/kalem/{id}/basvuru`, `GET rezervasyon/kalem/{id}/onaylar` | Gönderilen form görülemiyor ve düzeltilemiyor |
| B7 | **Katılım ve devamsızlık geçmişi** | `GET kayitlarim/{id}/katilimlarim`, `GET kayitlarim/kalan-hak/{programId}` | Başvurularım ekranında yok |

### Öncelik 3 — eksik özellik
| # | Özellik | Uçlar | Not |
|---|---|---|---|
| B8 | **Anketler** | `GET anket/bekleyenler`, `GET anket/{id}`, `POST anket/{id}/yanit` | `LiveDomain.surveys` kapalı, ekran yok |
| B9 | **Değerlendirme ve yorum** | `POST degerlendirme`, `GET degerlendirme/{tip}/{id}`, `.../hakkim`, `.../begen`, `.../bildir`, `GET degerlendirmelerim` | `LiveDomain.ratings` kapalı, ekran yok; `ortPuan` da okunmuyor |
| B10 | **Oturum yönetimi** | `GET profil/oturumlar`, `DELETE profil/oturumlar/{id}`, `POST profil/oturumlar/digerlerini-kapat` | Ayarlar'da "aktif cihazlar" yok |
| B11 | **KVKK onay durumu** | `GET/POST profil/onaylar` | Metin güncellenince yeniden onay alınamıyor |
| B12 | **Öğrencilik yenileme** (öğrenci indirimi) | `POST profil/ogrencilik-yenile`, `POST profil/cocuk/{id}/ogrencilik-yenile` | `LiveEndpoints`'te de yok |
| B13 | **Çocukları Bursa Hesabı'ndan yenile** | `POST auth/bursa-hesap/cocuklar/yenile` | Tanımlı, çağrılmıyor; yalnızca girişte eşitleniyor |
| B14 | **Belgelerim** | `GET dosya/belgelerim`, `GET dosya/{id}` | Yüklenen belgeler listelenmiyor |
| B15 | **Karne (puan ve gecikme geçmişi)** | `GET karnem` | Tanımlı, çağrılmıyor |
| B16 | **CMS sayfaları ve haberler** | `GET icerik/sayfa/{slug}` (SSS, yasal), `GET icerik/haberler`, `GET icerik/menu/{konum}` | SSS boş dönüyor; `icerik/sayfa/sss` ile çözülebilir |
| B17 | **Fiyat hesaplama** | `POST fiyat/hesapla` | İndirimli ve çocuk fiyatı detayda önceden gösterilmiyor |
| B18 | Hesap devri | `POST hesap-devir/talep`, `POST hesap-devir/{id}/onayla`, `POST hesap-devir/{id}/reddet` | `LiveEndpoints`'te yok |

### Öncelik 4 — gerekmeyebilir
`programlar/slug/{slug}`, `programlar/{id}/dersler`, `tesisler/{id}/hizmetler`, `egitmenler/{id}`, `takvim`,
`icerik/kategoriler`, `tema`, `diller`, `aktif-dil/*`, `captcha/*`, `profil/giris-baglantilari`,
`profil/yetkilerim`, `auth/giris-yontemleri`, `auth/cikis`. Mobil kendi dil dosyalarını ve OIDC çıkışını kullandığı
için bunlar şart değil.

## C. Altyapı eksikleri — mobilde

| # | Eksik | Kanıt | Not |
|---|---|---|---|
| C1 | **Push bildirimi yok** | `pubspec.yaml`'da `firebase_messaging` yok. `LiveDeviceService` hiçbir yerden çağrılmıyor (DI'ya bağlı değil) | Backend'de de `cihazlar/token` yok (D2), iki taraf da eksik |
| C2 | **5 alt sekmenin 3'ü "Çok yakında"** | `routes.dart:84` `liveUnavailableTabs = [opportunities, card, buan]` | App Store incelemesinde "tamamlanmamış uygulama" (2.1) red riski. Canlıda bu sekmeler gizlenebilir (web aynısını `OZELLIKLER` bayraklarıyla yapıyor) |
| C3 | Analytics bağlı değil | `analytics_service.dart:23` `TODO`: Firebase proje dosyaları yok | Yayın öncesi karar gerekiyor |
| C4 | Belgeler eskimiş | `live_endpoints.dart` başlığı v0.32.2'ye göre | v0.41.5'e göre güncellenmeli (uç listesi: `WEB_MOBIL_API_ESLEME.md`) |

## D. Backend'i bekleyen — mobil hazır, uç gelince kendiliğinden çalışır

| # | Eksik | Mobilde şu anki davranış |
|---|---|---|
| D1 | `POST bildirimlerim/{id}/okundu`, `POST bildirimlerim/okundu` | "Okundu" bilgisi yalnızca cihazda tutuluyor |
| D2 | `POST/DELETE cihazlar/token` | Push yok (C1) |
| D3 | `BildirimOzeti.hedefTipi` / `hedefId` | Bildirime dokununca ilgili ekrana gidilmiyor |
| D4 | `GET tesisler/yakinimda` | Mesafe telefonda hesaplanıyor. `TesisOzetDto`'da `enlem`/`boylam` zaten var, veri girilirse çalışır |
| D5 | `DELETE rezervasyon`; `SepetDto.rezervasyonBitis` / `sunucuZamani` | Kalemler tek tek siliniyor. Bitiş süresi kalemden ya da son yer tutmadan alınıyor |
| D6 | `ProgramDetayDto.basvuruDurumu` | Etkinlikte "başvurdun" durumu hep boş görünüyor |
| D7 | `GET opportunities` ve BUAN, üye kartı, harita, hikâye modülleri | Backend'de yok; web'de de kapalı |
| D8 | SSS ucu, vatandaşa açık indirim tanımı listesi, profil sayaçları | Boş liste ya da 0 gösteriliyor |

---

## Önerilen iş sırası (mobil)

1. **A1, A2 ve A4:** kayıt ve başvuru akışı (form, onay, grup, bekleme sorusu). Bunlar olmadan bazı programlara kayıt olunamıyor.
2. **A5:** görseller (küçük iş, görünür etkisi büyük).
3. **B1:** destek talebi detayı ve yanıt yazma.
4. **B2:** bekleme teklifleri. **A3:** kupon kodu.
5. **C2:** yayın öncesi "Çok yakında" sekmeleriyle ilgili karar.
6. **B3, B4 ve B7:** iade, telafi, katılım geçmişi.
7. **B8 ve B9:** anket ve değerlendirme ekranları.
8. **C1:** push bildirimi (backendin D2 ile birlikte).
