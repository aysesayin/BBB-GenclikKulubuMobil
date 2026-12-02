# Mobil Kayıt Akışı — Başvuru Bilgileri Adımı, Tek Kayıtlı Sepet ve Ödeme Düzeltmeleri — Tasarım

Tarih: 30 Kasım 2026 · Durum: **onaylandı (1 Ara 2026), 1. aşama uygulandı** · Seçilen yaklaşım: **A (mevcut ekranlara ara adım)**

> **1. aşamada yapılanlar (1 Ara 2026):** hedef 1–5, 8 ve 9 (başvuru bilgileri ekranı, grup/form/onay/beyan gönderimi, tek kayıtlı
> sepet, açık onaylı bekleme listesi, ön denetim, yer tutulamayan kalemin tanınması, mock). **Kalanlar:** hedef 6 (Başvurularım
> "Öde" → `odeme/baslat {kayitId}`) ve hedef 7 (ücretli etkinlikte onay sonrası ödemenin hemen başlaması).

## Amaç ve neden

Hedef, mobil uygulamanın web sitesindeki API'leri **eksiksiz** kullanması ve kayıtta web ile aynı davranması. Kayıt
akışı bu hedefin en kritik parçası. Mobil yer tutarken şunları **göndermiyor**:

- başvuru formu (`basvuruYanitlari`)
- onay metni kabulleri (`onayKabulleri`)
- grup seçimi (`grupId`)

Bu yüzden form ya da onay isteyen programlarda mobil kayıt **422** hatasıyla düşüyor. Ayrıca kontenjan doluyken
kullanıcıya sorulmadan bekleme listesine yazılıyor (`beklemeyeDus: true` sabit).

Aynı akışta üç sorun daha var:

1. Başvurularım'daki **"Öde" düğmesi sepete gidiyor, ama canlıda sepet boş.** Ödeme bekleyen kayıt, ücretli etkinlik
   dahil, mobilden ödenemiyor.
2. Mobil sepet birden fazla kalem taşıyor, ama sunucu sepetteki **bütün kalemleri tek seferde ve tek bir
   `beklemeyeDus` değeriyle onaylıyor.** Ödeme süresi de kısa (bkz. backend gerçekleri). Bunun sonuçları:
   - İkinci ücretli kayıt ödenemeden iptal oluyor.
   - Etkinlik başvurusu sepette bekleyen başka bir kaydı habersizce kesinleştiriyor.
   - Bir kalem için verilen bekleme onayı başka bir kaleme de uygulanıyor.
3. Mobil, yer tutulamayan (bekleme listesine gidecek) kalemi "5 dakika süre var" diye okuyor. Sepet sayacı da bu
   kalemi siliyor.

Referans uygulama web sitesi (`bbb-bbbgenclikkulubu/panel/site`):
- `app/servisler/rezervasyon.ts`
- `app/stores/cart.ts`
- `app/pages/basvuru/[programId].vue`

Backend v0.41.5.

## Bugünkü durum

**Web akışı:**
- Program detayında "kimin için" ve grup seçilir. Ardından tek başvuru sayfası şunları toplar:
  - form alanları ve sorular
  - onay maddeleri
  - sağlık beyanı, veli izni (çocuk adına başvuruda)
  - kontenjan doluysa "bekleme listesine yazıl" kutusu
  - kupon ve bakiye
- Gönderimde sırayla:
  1. **Sepetteki tüm açık kalemleri bırakır** (`stores/cart.ts:152` `acikKalemleriTemizle`, sayfada `:204`). Bu yüzden
     web hiçbir zaman birden fazla kalemi onaylamaz.
  2. Yer tutar (`POST rezervasyon`).
  3. Hemen onaylar (`POST rezervasyon/onayla`).
  4. Ödeme gerekiyorsa `POST odeme/baslat {kayitId, redirectUri}` çağırır.
- Sayfa açılırken ve seçim değişince `GET rezervasyon/on-denetim?programId&cocukId&grupId` çağrılır: `engel` gönderimi
  kapatır, `uyarilar` bilgi olarak gösterilir.

**Mobil akış:**
- Havuz, spor okulu ve tenis, `openSessions(itemId)` ile `SessionView`'a gider. Burada:
  - haftalık seans ızgarası
  - kimin için seçimi
  - yüzme onayı
  - "Sepete ekle" → `CartRepository.hold` → sepet (`CartView`: indirim, cüzdan, 5 dk sayaç) → ödeme
    (`checkout` → `PaymentLauncher.open`, ilk `odemeBekliyor` kalem).
- Etkinlikte `EventDetailView` "Başvur" tuşu `LiveEventService.apply` ile yer tutar ve hemen onaylar; gövdede
  yalnızca `programId` gider.
- Canlı `joinWaitlist` `live.yok` döndürür; dolu seans hücresinden bekleme listesine girilemiyor.

**Backend gerçekleri:**
- **Komutlar:**
  - `SepeteEkleCommand(ProgramId, CocukId?, Beyanlar?, GrupId?, BasvuruYanitlari?, OnayKabulleri?)`
  - `CheckoutCommand(BeklemeyeDus = true, BakiyeKullan, KuponKodu?)`. Onay **sepetteki bütün kalemleri** dolaşır
    (`SepetServisi.cs:425-500`).
- **Yer tutma ve kontenjan:**
  - Kontenjan doluysa kalem yine sepete girer, ama yer tutulmaz (`KONTENJAN_DOLDU`).
  - Yanıtta (`SepeteEklemeSonucu`) durum alanı yok. Yer tutulamadığı yalnızca `rezervasyonBitis == null` olmasından
    anlaşılır (`SepetServisi.cs:235-251`).
  - Bu kalemlerin sunucuda süresi dolmaz.
  - Onayda `beklemeyeDus=false` ise kalem düşer, `true` ise bekleme listesine yazılır.
- **Ödeme süresi:**
  - Onaylanan ücretli kayıt (`BEKLEMEDE`), panelden ayarlanan rezervasyon süresi içinde ödenmelidir (varsayılan
    5 dk, `KayitKurallari`).
  - Süre dolunca `odeme/baslat` `kayit.rezervasyon_doldu` döner (`OdemeServisi`) ve arka plan işi kaydı iptal eder.
- **Seans ve grup:** takvim seanslarının grupla bağı yok; yer tutma gövdesinde seans da yok.
- **`GET programlar/{id}` yanıtı:**
  - `gruplar[]`: `grupId, ad, dersGunleri, baslangicSaati, bitisSaati, notu, kalanKontenjan, beklemeListesiAcikMi`
  - `basvuruFormu.alanlar[]`: `alan, etiket, zorunlu, azamiUzunluk, secenekler?`
  - `basvuruFormu.sorular[]`: `soruId, metin, tip (METIN|SECIM|EVET_HAYIR), secenekler, zorunlu`
  - `onayMaddeleri[]`: `maddeId, baslik, icerik, zorunlu, metinHash`
  - ayrıca `kalanKontenjan`, `beklemeListesiAcikMi`
- **Yanıt ve onay anahtarları:**
  - Sabit alanda alan adı (`VELI_TELEFONU`), soruda `soru:{soruId}`.
  - EVET_HAYIR yanıtı tam olarak `"EVET"` / `"HAYIR"`.
  - Onay kabulü `maddeId → metinHash`; metin değiştiyse 422.
- **Beyanlar:**
  - `SAGLIK_BEYANI` ve `VELI_IZNI`, değer `"true"`.
  - Veli izni kuralı **katılımcının yaşına** bakar, kimin adına başvurulduğuna değil (`TemelDegerlendiriciler.cs:178+`).
    18 yaş altı kişi kendi adına başvurduğunda da istenebilir.
  - Yüzme beyanının anahtarı sabit değil, panelde kriter başına tanımlanan beceri kodu. Mobil bugün `YUZME_BILEN`
    varsayıyor; bu varsayım korunur.
  - Hangi beyanın zorunlu olduğu program detayında gelmez; eksikse yer tutma 422 döner.
- **Ödeme bekleyen kayıt:** sepet yeniden kurulmaz; ödeme doğrudan `odeme/baslat {kayitId}` ile başlar.

**Mock:** servis programları (havuz, spor okulu, tenis) için program detayı mock'u yok (`assets/mock` altında yalnızca
`services.items.*.sessions.json` var). Etkinlik mock'ları ayrı (`events.*.json`).

## Hedefler

1. Mobil yer tutma isteği web'in gönderdiği alanların hepsini gönderir: `grupId`, `basvuruYanitlari`, `onayKabulleri`,
   `beyanlar` (`SAGLIK_BEYANI`, `VELI_IZNI`). Mevcut yüzme beyanı da korunur.
2. Bu bilgileri toplayan ortak bir **"Başvuru bilgileri"** ekranı. Hem seans ekranından (havuz, spor okulu, tenis)
   hem etkinlik detayından açılır.
3. **Sepet aynı anda tek kayıt taşır** (web gibi). Yeni bir kayda başlarken sepetteki diğer kalem, kullanıcıya
   söylenerek bırakılır.
4. Kontenjan doluysa bekleme listesine yazılmak **kullanıcının açık onayıyla** olur; `beklemeyeDus` bu onaydan gelir.
5. Ön denetim (`rezervasyon/on-denetim`) engel ve uyarıları gönderimden önce gösterilir.
6. Başvurularım'daki "Öde" çalışır: `odeme/baslat {kayitId}` ve mevcut ödeme başlatıcı (dış tarayıcı + durum
   yoklaması). Süre dolduysa anlaşılır bir mesaj gösterilir.
7. Ücretli etkinlikte başvuru onaylanınca ödeme hemen başlar (web gibi).
8. Yer tutulamayan kalem doğru tanınır (bekleme listesi), sayaçla silinmez.
9. Mock modu bozulmaz.

## Hedef dışı

- Sepetin tamamen kaldırılması (yaklaşım B).
- Seçilen seansın sunucuya gönderilmesi. Backend'de alan yok; talep listesinde 2.4.
- Ödemede kupon kodu (`kupon/dogrula` + `kuponKodu`). Sonra ayrı küçük iş olarak yapılacak.
- İade, telafi, bekleme teklifleri ve katılım geçmişi ekranları.
- Gönderilmiş başvuruyu görme ve düzeltme (`kayitlarim/{id}/basvuru`).
- Belge yükleme kriteri. Sunucu Belgelerim'den çözüyor; eksikse 422 mesajı gösterilir.

## Anti-hedefler (çalışsa bile başarısızlık sayılır)

- Kullanıcı istemediği halde bekleme listesine yazılması.
- Kullanıcının haberi olmadan sepetteki bir kaydın kesinleşmesi ya da bırakılması.
- Zorunlu onay işaretlenmeden gönderim yapılabilmesi; gönderilen hash'in ekranda gösterilen metne ait olmaması.
- Basit bir havuz seansı için ekranın gereksiz soru yığınına dönmesi. Form ya da onay yoksa ekran tek bakışta
  geçilebilmeli.
- Canlıda mock veri görünmesi (`test/core/live_no_mock_test.dart` geçmeli).
- 422 hatasında kullanıcının doldurduklarını kaybetmesi.

## Kısıtlar

- Mimari korunur: freezed modeller, `XService` (mock) ve `LiveXService` (canlı) ayrımı, `mappers/`, repository,
  `LoadableViewModel`, `go_router`, `provider`, `lib/core/di/modules`.
- Yeni metinler `lib/l10n/parts/*_tr.arb` ve `*_en.arb` dosyalarına, iki dilde eklenir.
- `LiveEndpoints` dışında yol kullanılmaz.
- Testler `test/data/services/live/*_live_test.dart` (fikstürler `assets/live_fixtures/**`) ve `test/features/**`
  düzeninde yazılır.
- Commit'ten önce mesaj kullanıcıya gösterilir ve onay alınır.

## Yaklaşımlar

| | Yaklaşım | Artı | Eksi |
|---|---|---|---|
| **A (seçildi)** | Mevcut seans ve etkinlik ekranları ile yer tutma arasına ortak "Başvuru bilgileri" ekranı; sepet kalır ama tek kayıt taşır | Mevcut ekranlar ve testlerin çoğu korunur; ekran ileride B'nin çekirdeği olur | Seçilen seans yine sunucuya gitmez; sepet ekranı tek kalem için biraz fazla kalır |
| B | Web modeline tam geçiş: tek başvuru ekranı, yer tut + onayla + öde; sepet yalnızca "ödeme bekleyenler" | Web ile birebir | Sepet, seans ekranı ve testlerde büyük değişiklik |
| C | Ekran eklemeden, eksik alanları seans ekranının alt sayfasına sıkıştırmak | En az ekran | Uzun onay metinleriyle kullanılamaz; etkinlik için ayrıca kopyası gerekir |

Kullanıcı A'yı seçti (30 Kas 2026). Sepetin tek kayıt taşıması sunucunun "hepsini birlikte onayla" davranışı ve kısa
ödeme süresi yüzünden gerekli. Çoklu sepeti korumak, aynı sonuca daha karmaşık kurallarla varmak demek.

## Tasarım

### 1. Veri

**Yeni model `ProgramApplication`** (freezed, `lib/data/models/services/`), `GET programlar/{id}` yanıtından üretilir:

- `programId`, `title`, `left` (kalanKontenjan), `waitlistOpen`
- `groups: List<ApplicationGroup>`: `id`, `name`, `days` (1–7), `start`, `end`, `note?`, `left`, `waitlistOpen`
- `fields: List<ApplicationField>`: `key`, `label`, `required`, `maxLength`, `type` (`text` | `choice` | `yesNo`),
  `options`
  - Sabit alan: `key` = alan adı. Seçenek varsa `choice`, yoksa `text`.
  - Soru: `key` = `soru:{soruId}`, `maxLength` 500, tip `METIN`/`SECIM`/`EVET_HAYIR` → `text`/`choice`/`yesNo`.
- `consents: List<ApplicationConsent>`: `id` (maddeId), `title`, `body` (düz metin), `required`, `hash`

**Yeni model `ApplicationSubmission`** (yer tutma isteği):

- `programId`, `participantId`, `sessionId?` (yalnızca mock için), `groupId?`
- `answers: Map<String,String>` (boş değerler atılır)
- `consents: Map<String,String>` (maddeId → hash, yalnızca işaretlenenler)
- `health`, `parentConsent`, `swimConfirmed`, `waitlistConsent` (bool)

**`CartItem`'a** `waitlist` (bool, yer tutulamadı) ve `waitlistConsent` (bool) eklenir. **`CartHold`'a** `waitlist`
eklenir. Canlıda `rezervasyonBitis == null` ise `waitlist = true`, bitiş yok. Bugünkü "şimdi + 5 dk" varsayımı
(`cart_mappers.dart:40-44`) yalnızca yer tutulan kalemde kalır. Sepet okunurken kalemin `kalemDurumu ==
KONTENJAN_DOLDU` olması da `waitlist = true` sayılır.

### 2. Servisler

- **`FacilityService.programApplication(programId)`:** canlıda `GET programlar/{id}` → model. Mock'ta yeni mock
  dosyalarından gelir (bkz. 6. bölüm).
- **`CartService.hold(ApplicationSubmission s)`:** canlı gövde
  `{programId, cocukId?, grupId?, beyanlar?, basvuruYanitlari?, onayKabulleri?}`. Boş sözlükler gönderilmez.
  `beyanlar`: `SAGLIK_BEYANI`, `VELI_IZNI` ve yüzme onayı → `"true"`. Mock eski gövdeyle devam eder.
- **`CartService.precheck(programId, cocukId?, grupId?)`:** `LiveEndpoints.cartPrecheck` →
  `{block: PrecheckItem?, warnings: List<PrecheckItem>}`, `PrecheckItem{code, message}`. Mock boş döner.
- **`CartRepository` (tek kayıt kuralı):**
  - `hold` çağrılmadan önce sepette başka kalem varsa hepsi `removeItem` ile bırakılır. Kullanıcıya uyarı başvuru
    ekranında önceden gösterilir (3. bölüm).
  - Yer tutma başarılıysa kalemin `waitlistConsent` değeri saklanır (bellekte, kalem kimliğiyle).
  - `checkout` gövdesinde `beklemeyeDus` = tek kalemin `waitlist && waitlistConsent` değeri.
  - Sepetteki kalem `waitlist` ama onaysızsa (ekrandaki kontenjan bilgisi eskiyse) sepet ekranı bekleme onay kutusu
    gösterir; onaylanana ya da kalem kaldırılana kadar ödeme düğmesi kapalı kalır.
- **`ApplicationService.pay(kayitId)`:** canlıda `POST odeme/baslat {kayitId, redirectUri}` → `CheckoutResult`.
  Ödeme kimliği sepetteki yöntemle `LivePaymentTracker`'a yazılır. `kayit.rezervasyon_doldu` → "Ödeme süresi doldu,
  yeniden kayıt olman gerekiyor" mesajı.
- **`EventService.apply(ApplicationSubmission s, {idempotencyKey})`:** canlıda tek kayıt kuralıyla yer tutma, ardından
  `rezervasyon/onayla {beklemeyeDus: s.waitlistConsent, bakiyeKullan: false}`.
  - Yer tutma başarılı ama onay başarısızsa kalem `removeItem` ile bırakılır; sepette asılı kalmaz ve yeniden denemede
    409 alınmaz.
  - Kalem `odemeBekliyor` ise sonuç `paymentRequired(kayitId)` olur ve ekran ödemeyi hemen başlatır.

### 3. "Başvuru bilgileri" ekranı

Rota `Routes.apply(programId)` (korumalı). Parametreler (`extra`): `participantId?`, `sessionId?`, `slotStart?`,
`waitlistMode`, `source` (`session` | `event`). Tam sayfa ekran, `ApplicationFormViewModel`.

Açılırken yüklenenler: program başvurusu, profil, çocuklar, mevcut sepet (tek kayıt uyarısı için) ve ön denetim.
Boş bölüm hiç çizilmez.

```
┌ Başvuru bilgileri ───────────────────────┐
│ Yüzme Kursu · Atatürk Spor Kompleksi     │
│ ⓘ Sepetindeki "Tenis – Cmt 10:00"        │
│   bırakılacak.                            │
│ Kimin için   (•) Ben  ( ) Elif (9)        │
│ Grup         (•) Sal-Per 17:00 · 4 yer    │
│              ( ) Cmt 10:00 · Dolu         │
│ Sorular      Veli telefonu [__________]*  │
│              Alerji var mı? (Evet)(Hayır) │
│ Onaylar      [x] KVKK Aydınlatma  Oku ›  *│
│              [ ] Fotoğraf izni    Oku ›   │
│ Beyanlar     [x] Sağlık beyanı            │
│              [x] Veli izni (18 yaş altı)  │
│              [x] Yüzme biliyorum (havuz)  │
│ ⚠ Kontenjan dolu.                          │
│   [ ] Bekleme listesine yazılmak istiyorum │
│ ⓘ Ön denetim uyarıları / ⛔ engel          │
│ [ Sepete ekle ]   (etkinlikte: Başvur)    │
└───────────────────────────────────────────┘
```

Kurallar:
- **Tek kayıt uyarısı:** sepette bu programdan başka bir kalem varsa en üstte bilgi kutusu çıkar. Gönderim kalemi
  bırakır.
- **Kimin için:** profil + çocuklar. Seans ekranından gelindiyse oradaki seçim hazır gelir. Değişince ön denetim
  yeniden çağrılır.
- **Grup:**
  - Programda grup varsa seçim zorunlu; tek grup varsa otomatik seçilir.
  - Seans ekranından gelindiyse, gün ve saati seçilen seansa (`slotStart`) uyan grup önceden seçilir.
  - Dolu grup seçilebilir, ama bekleme kutusunu açar.
- **Form:** zorunlu alan boşsa gönderim kapalı; eksik alan adları düğmenin üstünde listelenir. `azamiUzunluk`
  uygulanır.
- **Onaylar:** "Oku" alt sayfada `icerik`'i düz metin olarak gösterir. Kutucuk her zaman işaretlenebilir (web gibi);
  zorunlular işaretlenmeden gönderim kapalı.
- **Beyanlar:**
  - Sağlık beyanı her zaman gösterilir.
  - Veli izni, katılımcı 18 yaşından küçükse gösterilir (çocuk ya da kendisi).
  - Yüzme onayı, seans ekranındaki mevcut kurala (`requiresSwimConfirmation`) göre bu ekrana taşınır.
- **Kontenjan:** seçili grubun (yoksa programın) `left <= 0` ise:
  - Bekleme açıksa "Bekleme listesine yazılmak istiyorum" kutusu çıkar. Kutu varsayılan olarak işaretsizdir;
    `waitlistMode` ile açıldıysa (kullanıcı "Bekleme listesine gir"e basmıştı) işaretli gelir. İşaretlenmeden gönderim
    kapalıdır ve düğme metni "Bekleme listesine yazıl" olur.
  - Bekleme kapalıysa "Kontenjan dolu" yazar ve gönderim kapalıdır.
  - Kontenjan boşsa kutu görünmez; `waitlistMode` ile açılmış olsa da normal yer tutulur.
- **Ön denetim:** `block` varsa sunucu mesajı kırmızı kutuda gösterilir ve gönderim kapanır. `warnings` sarı bilgi
  kutusudur.
- **Gönderim hatası (422/409):** ProblemDetails mesajı sayfanın altında gösterilir, doldurulanlar korunur. Ön denetim
  engel kodlarından biriyse engel kutusuna taşınır.

### 4. Akışlar

- **Seans ekranı:**
  - "Sepete ekle" doğrudan yer tutmaz; başvuru ekranını seçili program, katılımcı ve seansla açar. Başvuru ekranı yer
    tutar ve başarıda sepete gider.
  - Dolu hücredeki "Bekleme listesine gir" alt sayfası **canlıda** başvuru ekranını `waitlistMode` ile açar. Mock'ta
    mevcut `joinWaitlist` kalır.
  - Yüzme onayı kutusu seans ekranından kaldırılır.
- **Sepet:**
  - Tek kalem gösterir.
  - Sayaç yalnızca yeri tutulmuş kalemde çalışır; `waitlist` kalemde sayaç yoktur ve kalem sayaçla silinmez.
  - `waitlist` kalemde "Bekleme listesine yazılacaksın" etiketi gösterilir.
  - Ödeme gerekiyorsa ödeme başlatıcı hemen açılır (bugünkü davranış).
- **Etkinlik:**
  - "Başvur" ya da "Bekleme listesine katıl" başvuru ekranını `source=event` ile açar. Bekleme durumunda
    `waitlistMode` ile açılır.
  - Gönderimde `EventService.apply` çağrılır. Sonuca göre:
    - `applied` → detayda "Başvurdun"
    - `waitlisted` → detayda "Bekleme listesindesin"
    - `paymentRequired` → ödeme başlatıcı açılır, sonra Başvurularım'a gidilir.
- **Başvurularım "Öde":** `ApplicationsViewModel.pay(id)` → `ApplicationService.pay` → `PaymentLauncher.open`.
  Sonuçta liste yenilenir; süre dolduysa mesaj gösterilir.

### 5. Testler

- **Eşleyici:** yeni fikstür `assets/live_fixtures/services/program_detay_basvuru.json` (grup, sabit alan, üç soru tipi,
  iki onay maddesi) → `ProgramApplication`.
- **Canlı sepet:**
  - Yer tutma gövdesi doğru; boş sözlükler gönderilmiyor; `VELI_IZNI` yalnızca 18 yaş altında.
  - `rezervasyonBitis == null` → `waitlist`.
  - `beklemeyeDus` onaya göre.
- **`CartRepository`:** yer tutmadan önce diğer kalem bırakılıyor; onaysız `waitlist` kalemde ödeme kapalı.
- **`ApplicationFormViewModel`:** zorunlu alan ve onay kapısı, grup otomatik ve seansa göre ön seçimi, dolu + bekleme
  kutusu kapısı, `waitlistMode` ön işareti, ön denetim engeli, 422'de durumun korunması, tek kayıt uyarısı.
- **Sepet ekranı:** `waitlist` kalemde sayaç yok ve kalem silinmiyor.
- **Etkinlik başvurusu:** `paymentRequired` dalı; onay başarısız olunca kalemin bırakılması.
- **Başvurularım:** `pay` → ödeme başlatıcı; `kayit.rezervasyon_doldu` mesajı.
- **Seans ekranı widget testi:** "Sepete ekle" başvuru ekranına gidiyor.
- Mevcut testler (`live_no_mock_test`, sepet, seans, etkinlik) güncellenip yeşil kalmalı; `flutter analyze` temiz
  olmalı.

### 6. Mock modu

- **Servis programları:** başvuru verisi için `assets/mock` altına program başvuru dosyaları eklenir (en az bir
  programda grup, form ve onay; diğerlerinde boş). Dosya adı ve eşlemesi `MockInterceptor` düzenine göre yapımcıya
  bırakılır.
- **Etkinlikler:** mevcut `events.*.json` detayından boş form üretilir.
- **Sepet:** mock sepet tek kayıt kuralına uyar; kural repository katmanında olduğu için mock da aynı davranır.

## Kararlarım (kullanıcı onayı bekliyor)

1. **Sepet tek kayıt taşır.** Kullanıcı "hangisi mantıklı" diye sordu, ben önerdim. Gerekçe: sunucu sepetteki her
   şeyi birlikte onaylıyor ve ödeme süresi kısa; web de böyle çalışıyor.
2. **Başvuru ekranı her kayıtta açılır**, form ya da onay olmasa bile. Gerekçe: sağlık beyanı zorunluluğu ve ön
   denetim yalnızca sunucuda biliniyor; web de her kayıtta bu sayfayı gösteriyor.
3. **Bekleme kutusu varsayılan işaretsiz** (web'de işaretli). "Bekleme listesine gir"den gelindiyse işaretli gelir.
4. **Tam sayfa ekran** (alt sayfa değil). Gerekçe: uzun onay metinleri ve çok alanlı formlar.
5. **Ön denetim mesajları sunucunun Türkçe metniyle** gösterilir; İngilizce arayüzde de Türkçe görünür.
6. **Veli izni 18 yaş altı her katılımcıda** gösterilir (sunucu kuralına göre; web yalnızca çocukta gösteriyor).
7. **Yüzme onayı seans ekranından başvuru ekranına taşınır.**
8. **Grup, seans ekranından gelindiğinde seçilen seansın gün ve saatine göre önceden seçilir.**

## Yapımcıya bırakılanlar

- Dosya ve sınıf adları, eşleyicinin hangi dosyada duracağı, widget bölünmesi.
- Mock dosyalarının adları ve `MockInterceptor` eşlemesi; mock modda `ApplicationService.pay` için mock yanıt mı
  ekleneceği.
- Onay metni alt sayfasının görünümü (mevcut `AppSheet` benzeri bileşenlerle).
- Bekleme onayının bellekte nasıl saklanacağı.
