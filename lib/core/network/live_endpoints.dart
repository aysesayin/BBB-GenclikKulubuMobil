part of 'api_endpoints.dart';

/// Canlı Gençlik Kulübü API yolları (`ApiConfig.liveBaseUrl` altında). Zarf yok, hatalar RFC 9457.
/// Sayfalama `?sayfa=&boyut=` → `{kayitlar, sayfa, boyut, toplamKayit, …}`.
/// Kaynak: bbb-bbbgenclikkulubu `src/Modules/*/…Api/Controllers` (main `13548004`, 14 Ara 2026 ile doğrulandı; uç bazında eşleme
/// `docs/WEB_MOBIL_API_ESLEME.md`).
/// Burada olmayan yol KULLANILMAZ.
class LiveEndpoints {
  LiveEndpoints._();

  // Kimlik (yalnız Bursa Hesabı OIDC; yerel otp/giris/kayit 404)
  static const oidcStart = '/auth/bursa-hesap/baslat'; // {kayit, mobil} → {redirectUrl} (mobil kapalıysa 422 merkezi_kimlik.mobil_kapali)
  static const oidcCallback = '/auth/bursa-hesap/callback'; // {kod, durumToken, cihazTipi, cihazAdi} → TokenYaniti
  static const oidcLogout = '/auth/bursa-hesap/cikis'; // {refreshToken} → {cikisAdresi}
  static const childrenSync = '/auth/bursa-hesap/cocuklar/yenile';
  static const childAddStatus = '/auth/bursa-hesap/cocuklar/ekleme'; // GET {etkin} (anonim)
  // POST {refreshToken, tcKimlikNo, dogumTarihi, sorumlulukBeyani} + Idempotency-Key → 201 {profilId, yeniHesap, cocuklar}
  static const childAdd = '/auth/bursa-hesap/cocuklar';
  // DELETE {refreshToken} + Idempotency-Key → 200 CocukProfiliDto[] (409 cocuk_kaldirma.acik_kayit_var)
  static String childRemove(String id) => '/auth/bursa-hesap/cocuklar/${Uri.encodeComponent(id)}';
  // Çocuk başka veliye bağlıysa childAdd 409 `cocuk_ekleme.veli_onayi_gerekli` + `veliler[{secimKimligi, …}]` döner
  // (hesap karar 0005, ortak karar 0057). Hepsi {refreshToken, …} gövdeli; istek Bursa Hesabı'nda yaşar.
  // POST {refreshToken, secimKimligi} + Idempotency-Key → 201 CocukOnayIstegiDto
  static const childApprovalRequest = '/auth/bursa-hesap/cocuklar/onay-istegi';
  static String childApprovalStatus(String id) => '/auth/bursa-hesap/cocuklar/onay-istegi/${Uri.encodeComponent(id)}/durum';
  static String childApprovalResend(String id) => '/auth/bursa-hesap/cocuklar/onay-istegi/${Uri.encodeComponent(id)}/kod-gonder';
  static String childApprovalCode(String id) => '/auth/bursa-hesap/cocuklar/onay-istegi/${Uri.encodeComponent(id)}/kod'; // {refreshToken, kod}
  static String childApprovalCancel(String id) => '/auth/bursa-hesap/cocuklar/onay-istegi/${Uri.encodeComponent(id)}'; // DELETE
  static const childApprovalIncoming = '/auth/bursa-hesap/cocuklar/onay-istekleri'; // POST {refreshToken} → gelen istekler
  static String childApprovalApprove(String id) => '/auth/bursa-hesap/cocuklar/onay-istekleri/${Uri.encodeComponent(id)}/onayla';
  static String childApprovalReject(String id) => '/auth/bursa-hesap/cocuklar/onay-istekleri/${Uri.encodeComponent(id)}/reddet';
  // GET → {durumlar: {cocukEkleme, cocukKaldirma, profilDuzenleme, nitelikBasvurusu}}; her biri acik | yenidenBaglan | yakinda
  static const accountOps = '/auth/bursa-hesap/islemler';
  // POST {refreshToken, yeniTelefon} → {eskiTalepId, yeniTalepId, eskiMaskeli, yeniMaskeli, yenidenGonderSaniye, totpGerekli}
  static const phoneChangeStart = '/auth/bursa-hesap/profil/telefon/degisim';
  // POST {refreshToken, yeniTelefon, eskiTalepId, eskiKod, yeniTalepId, yeniKod, totpKodu?} → VatandasDto
  static const phoneChangeComplete = '/auth/bursa-hesap/profil/telefon/degisim/tamamla';
  // POST {refreshToken} → {dogrulamaTalebiId, kanal: sms|eposta, maskeliTelefon, maskeliEposta, yenidenGonderSaniye, totpGerekli};
  // DELETE {refreshToken} → 204 (bekleyen değişikliği iptal)
  static const emailChange = '/auth/bursa-hesap/profil/eposta/degisim';
  // POST {refreshToken, dogrulamaTalebiId, kod, yeniEposta, totpKodu?} → {maskeli, sonGecerlilik, kalanDeneme}
  static const emailChangeSubmit = '/auth/bursa-hesap/profil/eposta/degisim/tamamla';
  static const emailChangeVerify = '/auth/bursa-hesap/profil/eposta/degisim/dogrula'; // POST {refreshToken, kod} → VatandasDto
  // Fatura adresi (mobil-fatura.md §2): GET secenekler → {iller, ilceler{il: []}, adresEnKisa, adresEnUzun};
  // PUT {refreshToken, il, ilce, adres} + Idempotency-Key → 204
  static const invoiceAddress = '/auth/bursa-hesap/profil/fatura-adresi';
  static const invoiceAddressOptions = '$invoiceAddress/secenekler';
  // Merkez `invalid_scope` dönerse: POST {durumToken} → {redirectUrl} (izinsiz scope'lar çıkarılmış yeni giriş adresi)
  static const oidcScopeRejected = '/auth/bursa-hesap/scope-reddi';
  // Niteliklerim (öğrenci, engelli vb.): GET ?refreshToken… → başvurular; POST multipart (belge); DELETE {id} geri çek
  static const qualificationApplications = '/auth/bursa-hesap/nitelik-basvurulari';
  static String qualificationApplication(String id) => '/auth/bursa-hesap/nitelik-basvurulari/${Uri.encodeComponent(id)}';
  // Profil görseli (mobil-profil-gorseli.md): GET|DELETE [?cocukId=] · PUT avatar [?cocukId=] {avatarId} · POST fotograf
  // (multipart `dosya`, yalnız kendisi). Hepsi X-Oturum-Token; yazanlar Idempotency-Key → ProfilGorseliDto
  static const profilePicture = '/auth/bursa-hesap/profil/gorsel';
  static const profilePictureAvatar = '/auth/bursa-hesap/profil/gorsel/avatar';
  static const profilePicturePhoto = '/auth/bursa-hesap/profil/gorsel/fotograf';
  static const refreshToken = '/auth/token-yenile'; // {refreshToken} → TokenYaniti

  // Profil
  static const profile = '/profil'; // GET VatandasDto, PUT
  static const profileLanguage = '/profil/dil';
  static const profileCardColor = '/profil/kart-rengi'; // PUT {kartRengi} → {kartRengi}
  static const profileInterests = '/profil/ilgi-alanlari'; // GET {kodlar, secenekler}, PUT {kodlar} (tam liste)
  static const children = '/profil/cocuklar';
  // GET → ProfilErisimDto {profil: COCUK|YETISKIN, izinler, baglamaYolu, cikisOnayiGerekli, pinTanimli} (mobil-cocuk-profili §4)
  static const profileAccess = '/profil/erisim';
  // Çocuğun çıkışı (mobil-cocuk-profili §5); gövdede bu cihazın refresh token'ı (`refreshToken`, gönderim anında
  // güncellenir: LiveTokenInterceptor.childSessionPrefix).
  static const childSessionPrefix = '/cocuk-oturumu/';
  static const childSignOut = '/cocuk-oturumu/cikis'; // POST {refreshToken, pin} → 204
  static const childSignOutRequest = '/cocuk-oturumu/cikis-istegi'; // POST {refreshToken} → {istekId, durum, sonGecerlilik}
  static String childSignOutRequestStatus(String id) => '/cocuk-oturumu/cikis-istegi/${Uri.encodeComponent(id)}'; // GET
  static String childSignOutRequestCode(String id) =>
      '/cocuk-oturumu/cikis-istegi/${Uri.encodeComponent(id)}/kod'; // POST {refreshToken, kod} → 204
  // Cihaz bağlama (mobil-cocuk-profili §3): veli kodu/QR'ı, çocuğun cihazı bağlanır (anonim), "Bu cihazı çocuğa ata".
  static const childConsentText = '/onay-metinleri/cocuk-profili'; // GET (anonim) → {id, tip, surum, baslik, icerik, yayinTarihi}
  // POST {veliBeyani, onayMetniId} → {kod, baglamaId, qrYuku, sonGecerlilik}
  static String childLinkCode(String childId) => '/cocuklar/${Uri.encodeComponent(childId)}/baglama-kodu';
  static const childLink = '/cocuk-oturumu/bagla'; // POST {kod, baglamaId?, cihazTipi, cihazAdi} (Authorization YOK) → TokenYaniti
  static const childAssign = '/cocuk-oturumu/ata'; // POST {cocukId, refreshToken, cihazAdi, veliBeyani, onayMetniId} → TokenYaniti
  // Veli: çocuk yönetimi (mobil-cocuk-profili §6; veli token'ı, çocuk token'ı 403 `cocuk.veli_gerekli`).
  static String _child(String id) => '/cocuklar/${Uri.encodeComponent(id)}';
  static String childSummary(String id) => '${_child(id)}/ozet'; // GET → CocukOzetiDto
  static String childDevices(String id) => '${_child(id)}/oturumlar'; // GET → CocukCihaziDto[]
  static String childDevice(String id, String sessionId) =>
      '${_child(id)}/oturumlar/${Uri.encodeComponent(sessionId)}'; // DELETE → 204 (bulunamayan da 204)
  static String childSignOutRequests(String id) => '${_child(id)}/cikis-istekleri'; // GET → CikisIstegiVeliDto[]
  static String childSignOutApprove(String id, String requestId) =>
      '${_child(id)}/cikis-istekleri/${Uri.encodeComponent(requestId)}/onayla'; // POST → 204
  static String childPermissions(String id) => '${_child(id)}/erisim'; // GET / PUT {izinler: {OYUN: false}} → CocukErisimDto
  static String childPin(String id) => '${_child(id)}/pin'; // PUT {pin} → 204 (400 cocuk.pin_gecersiz)
  static const sessions = '/profil/oturumlar';
  static String session(String id) => '/profil/oturumlar/$id';
  static const closeOtherSessions = '/profil/oturumlar/digerlerini-kapat';
  static const loginLinks = '/profil/giris-baglantilari';
  // GET/POST; ?programId= o programın kurumunun metin setini okur/onaylar (proje kararı 0015; yoksa genel set)
  static const consents = '/profil/onaylar';
  static const consentTexts = '/onay-metinleri'; // ?programId= (kurum seti)
  static String legalPage(String type) => '/onay-metinleri/yasal/$type'; // GET (anonim) → OnayMetniGorunumu; yayında değilse 404
  // GET (anonim) → TemaGorunumu {renkler, cssDegiskenleri {--c-primary, --c-secondary, --c-cta …}, logo …}; panel › Tema
  static const siteTheme = '/tema';
  static const reportCard = '/karnem';
  // Sınav sonuçlarım (kendi + 18 yaş altı çocuklar; yalnız yayımlanmış). Görülemeyen sonuç 404 sonuc.satir_bulunamadi
  static const examResults = '/sinav-sonuclarim'; // GET → [SinavSonucumDto]
  static String examResult(String id) => '/sinav-sonuclarim/${Uri.encodeComponent(id)}'; // GET → SinavSonucumDetayDto
  static String examResultReport(String id) => '${examResult(id)}/rapor'; // GET → {adres} (5 dk geçerli PDF adresi)
  static String loginLink(String id) => '/profil/giris-baglantilari/${Uri.encodeComponent(id)}'; // DELETE

  // Bildirim / destek / anket / değerlendirme
  static const notifications = '/bildirimlerim';
  static String notificationRead(String id) => '/bildirimlerim/$id/okundu'; // POST 204
  static const notificationsReadAll = '/bildirimlerim/tumunu-oku'; // POST → {guncellenen}
  static const notificationsUnreadCount = '/bildirimlerim/okunmamis-sayisi'; // GET → {sayi}
  static const notificationPrefs = '/bildirim-tercihlerim';
  static const deviceToken = '/cihazlar/token'; // POST {platform, token, uygulamaSurumu} + X-Mevcut-Refresh-Token / DELETE {token} → 204
  static const tickets = '/ticketlarim';
  static const ticketCreate = '/ticket';
  static String ticket(String id) => '/ticket/$id';
  static String ticketMessage(String id) => '/ticket/$id/mesaj';
  static const ticketCategories = '/ticket-kategorileri';
  static const pendingSurveys = '/anket/bekleyenler';
  static String survey(String id) => '/anket/$id';
  static String surveyAnswer(String id) => '/anket/$id/yanit';
  static const generalSurveys = '/anketler/genel'; // oturumsuz da; oturumla yaş sınırı + yanitlandi
  static String generalSurveyAnswer(String templateId) => '/anketler/genel/${Uri.encodeComponent(templateId)}/yanit';
  static const rate = '/degerlendirme';
  static String ratingLike(String id) => '/degerlendirme/$id/begen';
  static String ratingReport(String id) => '/degerlendirme/$id/bildir';
  static String ratings(String targetType, String targetId) => '/degerlendirme/$targetType/$targetId';
  static String myRating(String targetType, String targetId) => '/degerlendirme/$targetType/$targetId/hakkim';
  static const myRatings = '/degerlendirmelerim';
  static const favoriteToggle = '/favori';
  // Antrenman branşları (herkese açık; sayfa yayında değilse 404) ve sporcu aidatları (oturumla)
  static const trainingBranches = '/antrenman/branslar';
  static String trainingBranch(String slug) => '/antrenman/branslar/${Uri.encodeComponent(slug)}';
  static const dues = '/aidatlarim';
  static const duesPayments = '/aidatlarim/odemeler';
  // Antrenman üye onayı (GK-038; yalnız yetişkin, çocuk 403 cocuk.veli_gerekli): bekleyenler, kabul (204; 422
  // sepet.onay_eksik / onay.metin_yayinda_degil / antrenman.cinsiyet_sarti, 404 antrenman.onay_bulunamadi), ret (204).
  static const trainingApprovals = '/antrenman/onay-bekleyenler';
  static String trainingApprovalAccept(String athleteId) => '$trainingApprovals/${Uri.encodeComponent(athleteId)}/kabul';
  static String trainingApprovalReject(String athleteId) => '$trainingApprovals/${Uri.encodeComponent(athleteId)}/reddet';
  static const duesPayInfo = '/aidatlarim/odeme-bilgisi'; // GET → {iadeKosulu?, faturaAdresiGerekli}
  static const duesPay = '/aidatlarim/odeme'; // POST; yanıt odeme/baslat ile aynı
  static const favorites = '/favorilerim';

  // Katalog (herkese açık)
  static const facilities = '/tesisler';
  static String facility(String slug) => '/tesisler/$slug';
  static String facilityServices(String id) => '/tesisler/$id/hizmetler';
  static const sportBranches = '/spor-dallari';
  static const categories = '/kategoriler';
  static const programs = '/programlar';
  static String program(String id) => '/programlar/$id';
  static String programBySlug(String slug) => '/programlar/slug/$slug';
  // Projeler: etkin (yayında, tarih aralığında) ve görünür programı olan projeler; programları `programlar?projeSlug=`.
  static const projects = '/projeler';
  static String project(String slug) => '/projeler/${Uri.encodeComponent(slug)}';
  static String programLessons(String id) => '/programlar/$id/dersler';
  static String programCalendar(String id) => '/programlar/$id/takvim';
  static String programConditions(String id) => '/programlar/$id/sartlar'; // ?cocukId= → KatilimSartlariDto (beyanlar, belge, veli kaydı)
  static const calendar = '/takvim';
  static const terms = '/donemler';
  static String trainer(String id) => '/egitmenler/$id';
  static const priceCalc = '/fiyat/hesapla';
  static String programGroupAvailability(String id) => '/programlar/$id/gruplar/uygunluk'; // ?cocukId=
  static String programSeries(String id) => '/programlar/$id/seri'; // "Diğer dönemler"
  static const facilityCategories = '/tesis-kategorileri';
  static const ageGroups = '/yas-gruplari';
  // Genel arama (site ile aynı uç): ?q=&kategori=&limit=&atla=&dil=&niyet=SAYFA → {sorgu, toplam, gruplar[]}
  static const search = '/arama';
  static const searchPopular = '/arama/populer'; // ?dil=&limit= → {dil, sorgular[]}
  static const searchClick = '/arama/tiklama'; // POST {sorgu, kategori, dil?, niyet?} → 204

  // Rezervasyon (sepet) / kayıtlar / bekleme / telafi / iade
  static const cart = '/rezervasyon'; // GET SepetDto, POST yer tut (bitiş yer-tut yanıtında; sunucu saati `Date` başlığından)
  static const cartPrecheck = '/rezervasyon/on-denetim';
  static String cartItem(String id) => '/rezervasyon/kalem/$id';
  static String cartItemApplication(String id) => '/rezervasyon/kalem/$id/basvuru';
  static String cartItemConsents(String id) => '/rezervasyon/kalem/$id/onaylar';
  static const cartConfirm = '/rezervasyon/onayla';
  static const registrations = '/kayitlarim';
  static String registrationAttendance(String id) => '/kayitlarim/$id/katilimlarim';
  static String registrationApplication(String id) => '/kayitlarim/$id/basvuru';
  static String registrationConsents(String id) => '/kayitlarim/$id/onaylar';
  static String remainingQuota(String programId) => '/kayitlarim/kalan-hak/$programId';
  static String registrationCancel(String id) => '/kayitlarim/$id/iptal';
  static String registrationQr(String id) => '/kayitlarim/$id/qr';
  static String registrationCancelPreview(String id) => '/kayitlarim/$id/iptal-onizleme';
  static const applicationSuggestions = '/rezervasyon/basvuru-onerileri'; // ?cocukId= hesap/önceki başvurudan öneriler
  // İstenen belgeler (proje kararı 0013): ?programId&cocukId → [{sartId, ad, aciklama, zorunlu, oncekiKararGecerli}];
  // sepete eklemede `istenenBelgeler {sartId: belgeId}` (dosya `varlikTipi=KAYIT`)
  static const requiredDocuments = '/rezervasyon/istenen-belgeler';
  static String registrationDocuments(String id) => '/kayitlarim/$id/belgeler'; // GET KayitBelgemDto[]
  // PUT {belgeId} → {kayitDurumu, belgeDurumu, belgeYuklemeBitis} (yalnız UYGUN_DEGIL belge yeniden yüklenir)
  static String registrationDocument(String id, String docId) => '/kayitlarim/$id/belgeler/$docId';
  // İptal talebi (proje kararı 0014): ödemeli kaydın tek iptal yolu. POST {aciklama?, belgeId?} → 201 IptalTalebiOzetDto
  // (belge `varlikTipi=IPTAL_TALEBI`); 409 kayit.iptal_talebi_mevcut. Ödemeli kayıtta `iptal` 409 kayit.iptal_onay_gerekir.
  static String registrationCancelRequest(String id) => '/kayitlarim/$id/iptal-talebi';
  static String registrationCancelRequestWithdraw(String id) => '/kayitlarim/$id/iptal-talebi/geri-cek'; // POST → IptalTalebiOzetDto
  static const waitlistOffers = '/bekleme-teklifleri';
  static String waitlistAccept(String id) => '/bekleme-teklifleri/$id/kabul';
  static String waitlistReject(String id) => '/bekleme-teklifleri/$id/red';
  static const makeupRequests = '/telafi/taleplerim';
  static const makeupRequest = '/telafi/talep';
  static String makeupCancel(String id) => '/telafi/$id/iptal';
  // Yalnız liste kaldı: vatandaşın `iade/talep` ve `iade/hesapla/{id}` uçları 14 Ara 2026'da kalktı (iade iptal talebiyle).
  static const refundRequests = '/iade/taleplerim';

  // Ödeme / bakiye / kupon / indirim / dosya
  static const paymentStart = '/odeme/baslat'; // {kayitId, redirectUri, kart, taksitSayisi, onayMetniIdler?, iadeKosuluOnayi?} → OdemeBaslatSonucu
  // GET (anonim) ?programId= | ?aidat=true → OnayMetniGorunumu[]; boş liste = ödemede onay istenmez (proje kararı 0016)
  static const paymentConsents = '/onay-metinleri/odeme';
  static const paymentSummary = '/odeme/taksit-secenekleri'; // ?kayitId= → {hizmetBedeli, bakiyeDusumu, iadeKosulu?, faturaAdresiGerekli, …}; taksit kullanılmaz
  static const invoices = '/faturalarim'; // GET → [{id, kayitId?, aidatOdemesiId?, durum, belgeNo?, pdfVar}]
  static String invoicePdf(String id) => '/faturalarim/${Uri.encodeComponent(id)}/pdf'; // GET → application/pdf (422 efatura.*)
  static String paymentStatus(String id) => '/odeme/$id/durum';

  /// Sitenin 3D ara sayfası (Nitro, API değil): gövdede `anahtar` ile POST edilir, bankaya otomatik form gönderir.
  static String paymentBankPage(String attemptNo) => '${ApiConfig.liveSiteUrl}/odeme/3d/${Uri.encodeComponent(attemptNo)}';

  /// Bankadan dönüşün son adımı: site `/odeme/donus/{no}` sonucu API'ye iletip buraya (`/odeme?deneme={no}`) yönlendirir.
  static const paymentResultPath = '/odeme';
  static const balance = '/bakiyem'; // ?programId= → {bakiye, sonHareket, hesaplar[] {kurumId?, kurumAdi?, bakiye}, kullanilabilir?}
  static const balanceMovements = '/bakiye/hareketler'; // ?sayfa&boyut&kurumId&genel → satırda kurumId, kurumAdi (null = genel)
  static const coupons = '/kuponlarim';
  static const couponAdd = '/kupon/ekle';
  static const couponVerify = '/kupon/dogrula';
  static const myDiscounts = '/indirimlerim';
  // ?programId&tutar(₺, nokta ayraç)&cocukId → IndirimOnizlemeDto; yetişkin oturumu ister (çocukta 403), cache'lenmez
  static const discountPreview = '/indirim/onizleme';
  static const discountDefinitions = '/indirim/tanimlar';
  static const discountApply = '/indirim/basvur';
  static const fileUpload = '/dosya/yukle';
  static String fileComplete(String id) => '/dosya/$id/tamamla';
  static String file(String id) => '/dosya/$id';

  /// Belgeyi görüntüleme: `GET dosya/{id}` + bu sorgu → `{url}` (imzalı, 15 dk, satır içi; yalnız sahibi alır; belge
  /// `AKTIF` ve `TEMIZ` değilse 404 `{kod: dosya.erisilemez}` → yer tutucu). Adres saklanmaz, süresi geçince yeniden
  /// istenir. Erişim sunucuda `GORUNTULEME` olarak loglanır (Çek Kazan fotoğrafı, sözleşme §6.8).
  static const fileViewQuery = <String, Object>{'goruntule': true};
  static const myFiles = '/dosya/belgelerim';

  // Dijital üye kartı
  static const cardCode = '/kartim/kod'; // POST → {kod, kisaKod, gecerlilik, sunucuZamani}

  /// Herkese açık medya (`medya/{id}/icerik`, oturumsuz): süreli imzalı adrese 302 verir. Görsel bileşenleri Dio'dan
  /// geçmediği için tam adres döner.
  static String mediaUrl(String id) => '${ApiConfig.liveBaseUrl}/medya/${Uri.encodeComponent(id)}/icerik';

  // Fırsatlar (web sitesiyle aynı uçlar; konum yalnız mesafe için, saklanmaz)
  static const opportunities = '/firsatlar'; // ?kategori=&siralama=ONERILEN|BITIS|YENI|YAKIN&enlem=&boylam=&sayfa=&boyut= → sayfalı FirsatOzeti
  static const opportunityCategories = '/firsatlar/kategoriler'; // → [{kategori, firsatSayisi}]
  static String opportunity(String id) => '/firsatlar/$id'; // ?enlem=&boylam= → FirsatDetayi (uygunluk oturumla)
  // Sitedeki adresle (`/firsatlar/{slug}`) aynı detay; 404 slug yok ya da görünmüyor.
  static String opportunityBySlug(String slug) => '/firsatlar/slug/${Uri.encodeComponent(slug)}';
  static String opportunityClaim(String id) => '/firsatlar/$id/talep'; // POST, Idempotency-Key → FirsatTalebiSonucu
  // Kasada okutma (KASADA_QR, karar 0010): POST {f, y, k} ya da kısa kodla {k} → FirsatKullanimSonucu.
  // KASADA_QR fırsatta `talep` 422 firsat.qr_ile_kullanilir döner.
  static const opportunityRedeem = '/firsatlar/okut';
  static const myOpportunities = '/firsatlarim'; // ?durum=AKTIF|KULLANILDI|SURESI_DOLDU&sayfa=&boyut= → sayfalı FirsatimOzeti

  // Firma paneli (iş ortağı yetkilisi, karar 0010)
  static const firmMemberships = '/firma/yetkililigim'; // → [{isOrtagiId, ad, logoMetni, logoUrl}]
  static const firmInviteInfo = '/firma/davet/bilgi'; // POST {kod}
  static const firmInviteAccept = '/firma/davet/kabul'; // POST {kod}
  static String firmPanel(String partnerId) => '/firma/${Uri.encodeComponent(partnerId)}';
  static String firmQr(String partnerId, String oppId) =>
      '/firma/${Uri.encodeComponent(partnerId)}/firsatlar/${Uri.encodeComponent(oppId)}/qr';
  static String firmUsages(String partnerId) => '/firma/${Uri.encodeComponent(partnerId)}/kullanimlar';
  static String firmLegacyCodeVerify(String partnerId) => '/firma/${Uri.encodeComponent(partnerId)}/eski-kod/dogrula';
  static String firmLegacyCodeUse(String partnerId) => '/firma/${Uri.encodeComponent(partnerId)}/eski-kod/kullan';

  // BU'AN görevleri (puan Bursa Hesabı cüzdanına yazılır; bakiye ucu bu API'de yok)
  static const buanTasks = '/buan/gorevler'; // → [BuanGorevGorunumu] (oturumla kişi durumu dolar)
  static String buanTaskComplete(String code) => '/buan/gorevler/$code/tamamla'; // POST {metin?} → GorevTamamlamaSonucu
  static const buanInviteLink = '/buan/davet-baglantim'; // → DavetBaglantisi {kod, baglanti, eslesen, tamamlanan, kazanilanPuan}
  static const facilityCheckIn = '/tesis-girisi'; // POST {tesisId, kod, enlem, boylam, dogruluk} → TesisGirisiSonucu
  static const buanMyTasks = '/buan/gorevlerim'; // ?sayfa=&boyut=&tur= → sayfalı GorevlerimSatiri {…, tur, konu?, belgeId?}

  /// `buan/gorevlerim` tür süzgecinin parametresi; tekrarlanabilir (`?tur=FIKIR&tur=FOTOGRAF`), süzgeç sunucudadır.
  /// Değer liste verilir: Dio listeyi tekrarlanan parametre olarak yazar (`ListFormat.multi`, varsayılan).
  static const buanMyTasksType = 'tur';
  // Görev + bonus tek listede (`?sayfa=&boyut=` → sayfalı GecmisSatiri {id, kaynak BUAN|BONUS, ad, tutar, durum, tarih,
  // gorevKodu?, gorevTuru?, bonusTuru?, retGerekcesi?}); eski sunucuda 404 → `buan/gorevlerim`.
  static const buanHistory = '/buan/gecmisim';
  // Bakiye kutusunun tek kaynağı → {harcanabilir?, rezerve?, toplamKazanilan, harcanan?, onayBekleyen, cuzdan}.
  static const buanSummary = '/buan/ozetim';
  static const buanMobileStatus = '/buan/mobil-durumu'; // oturumsuz → {etkin}
  static const buanSteps = '/buan/adim'; // POST {tarih, adimSayisi, cihazKimligi, kaynak} (mobil kanal) → kazanım
  static const buanAppLogin = '/buan/uygulama-girisi'; // POST {cihazKimligi} (mobil kanal), günde bir
  static const buanStreak = '/buan/seri'; // oturumlu → {gun, bugunGirildi, enUzun, bonusGunu?, bonusPuani?, hafta[] {tarih, girildi, bugun}}
  static const buanLevel = '/buan/seviye'; // oturumlu → {seviye, ad, sonrakiAd?, toplam, sonrakineKalan, ilerleme, seviyeler[] {sira, ad, esik}}
  static const buanBadges = '/buan/rozetler'; // oturumlu → [{id, ad, aciklama?, ikon, kosulTuru, kosulKazanimTuru?, hedef, mevcut, kazanildi, kazanmaAni?, bonus}]
  static const buanLeague = '/buan/lig'; // ?kapsam=GENEL|ILCE&kademe= → LigGorunumu
  static const buanLeagueJoin = '/buan/lig/katilim'; // POST {onay, ilceKodu} katıl / ilçe değiştir, DELETE ayrıl → LigGorunumu
  static const buanLeagueChildren = '/buan/lig/cocuklar'; // veli → [{cocukId, ad, hesapVar, yetiskin, katiliyor, ilceKodu}]
  static String buanLeagueChildJoin(String childId) => '/buan/lig/cocuklar/${Uri.encodeComponent(childId)}/katilim'; // POST/DELETE
  // İzle kazan (VIDEO_IZLE): POST {} → {izlemeToken, …}; tamamla POST {izlemeToken}
  static String buanWatchStart(String code) => '/buan/gorevler/${Uri.encodeComponent(code)}/izleme';
  static String buanWatchComplete(String code) => '/buan/gorevler/${Uri.encodeComponent(code)}/izleme/tamamla';
  // Bilgi yarışması (BILGI_YARISMASI, sözleşme §6.10). Başlat POST {} → {yarismaToken, sorular[{id, soru,
  // secenekler[4]}], soruSuresiSaniye, azamiCevapSaniye, gecmeEsigi, sonGecerlilikAni} (doğru şık YOK). Cevap POST
  // {yarismaToken, soruId, secenek: 0–3 | null, sureMs} → {dogru, dogruSecenek, aciklama?, sureAsildi}. Tamamla POST
  // {yarismaToken} → {dogruSayisi, toplam, gecmeEsigi, gecti, tamamlama: GorevTamamlamaSonucu | null}.
  static String buanQuizStart(String code) => '/buan/gorevler/${Uri.encodeComponent(code)}/yarisma';
  static String buanQuizAnswer(String code) => '/buan/gorevler/${Uri.encodeComponent(code)}/yarisma/cevap';
  static String buanQuizComplete(String code) => '/buan/gorevler/${Uri.encodeComponent(code)}/yarisma/tamamla';
  // Kazanım kutlaması (web ile ortak "görüldü" damgası): GET → {ogeler[], toplamPuan, sonAn, seri}; POST {an} → 204
  static const buanCelebrations = '/buan/kutlamalar';
  static const buanCelebrationsSeen = '/buan/kutlamalar/goruldu';
  // Hediye pazarı (katalog ve talep Bursa Hesabı'nda; GK aracı). Kapalıyken 503 hediye.kapali.
  static const giftMarket = '/hediye-pazari'; // oturumsuz → {etkin}
  static const gifts = '/hediyeler'; // → [HediyeKarti] (uygunluk kişiye göre)
  static String gift(String id) => '/hediyeler/$id'; // → HediyeKarti
  // POST {teslimAdresi?, cuzdanSahibiCocukId?} + Idempotency-Key → HediyeAlimSonucu (kalanBakiye: düşülen cüzdan)
  static String giftBuy(String id) => '/hediyeler/$id/al';
  static const giftBalance = '/hediye-bakiyem'; // → {bakiye, rezerve, harcanabilir}
  // Yalnız yetişkin (çocuk 403 cocuk.veli_gerekli) → {cocukCuzdaniAcik, kendi, cocuklar[{cocukId, ad, harcanabilir, merkezHesabiVar}]}
  static const giftWallets = '/hediye-cuzdanlarim';
  static const myGifts = '/hediyelerim'; // ?sayfa=&boyut= → sayfalı HediyeTalebiGorunumu
  static const myPoints = '/puanlarim'; // ?sayfa=&boyut= → PuanlarimSonucu (BU'AN + program tamamlama; bakiye yok)
  static const pointMovements = '/puan-hareketlerim'; // Bursa Hesabı puan hareketleri (pazar açıkken)

  // İçerik / dil
  static const homeContent = '/icerik/anasayfa'; // ?platform=MOBIL (slider bloğu platforma göre süzülür)
  static const news = '/icerik/haberler';
  static const announcements = '/icerik/duyurular';
  static const contentCategories = '/icerik/kategoriler';
  // Puansız Bilgi Yarışması turu (anonim; oturum varsa tur kişiye bağlanır). Başlat POST {adet, dil} → {turId,
  // sorular[{id, soru, secenekler[{id, metin}]}], sonGecerlilikAni} (doğru şık YOK). Denetim POST {turId, soruId, sikId}
  // → {dogruMu, dogruSikId, aciklama?}. turId yalnız gövdede (adrese konmaz, loglanmaz).
  static const quizTour = '/icerik/bilgi-yarismasi/tur';
  static const quizTourCheck = '/icerik/bilgi-yarismasi/tur/denetim';
  static String page(String slug) => '/icerik/sayfa/$slug';
  static const banners = '/icerik/bannerlar'; // ana sayfa bannerları
  // Keşfet düzeni (anonim): {alanlar[{kod, acik, kimler}], kisayollar[{kod, acik}]}; panelde kaydedilmediyse boş.
  static const homeLayout = '/mobil/kesfet';
  static const pageSlider = '/icerik/slider'; // ?yol=<site yolu | ekran:buan>&platform=MOBIL&dil= → 204 slider yok
  static const popups = '/icerik/popuplar'; // ?yol=ekran:<ad>&platform=MOBIL&dil= (kitle/sıklık uygulamada)
  static const faq = '/icerik/sss'; // ?kategori=<kod>&dil= (kod panelden; ekran bölümleri sabit kodunu ister)
  // Görünür ve yayında sorusu olan kategoriler [{kod, ad, sira}], panel sırasıyla (anonim). Eski sunucuda 404: SSS
  // sayfası düz listeye döner.
  static const faqCategories = '/icerik/sss/kategoriler'; // ?dil=
  // Uygulama hataları (anonim; panelde Sistem logları). Site ve panelin tarayıcı hatalarıyla aynı uç.
  static const clientErrors = '/client-hatalari';
  static const languages = '/diller';
}
