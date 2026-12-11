part of 'api_endpoints.dart';

/// Canlı Gençlik Kulübü API yolları (`ApiConfig.liveBaseUrl` altında). Zarf yok, hatalar RFC 9457.
/// Sayfalama `?sayfa=&boyut=` → `{kayitlar, sayfa, boyut, toplamKayit, …}`.
/// Kaynak: bbb-bbbgenclikkulubu `src/Modules/*/…Api/Controllers` (v0.32.2 ile doğrulandı, 26 Kas 2026).
/// Burada olmayan yol KULLANILMAZ. `[yayında değil]` işaretli uçlar backend'de henüz yok; uyarlayıcı 404'te eski
/// davranışa döner.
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
  static const refreshToken = '/auth/token-yenile'; // {refreshToken} → TokenYaniti
  static const logout = '/auth/cikis';
  static const loginMethods = '/auth/giris-yontemleri';

  // Profil
  static const profile = '/profil'; // GET VatandasDto, PUT
  static const profileLanguage = '/profil/dil';
  static const children = '/profil/cocuklar';
  static const sessions = '/profil/oturumlar';
  static String session(String id) => '/profil/oturumlar/$id';
  static const closeOtherSessions = '/profil/oturumlar/digerlerini-kapat';
  static const loginLinks = '/profil/giris-baglantilari';
  static const myPermissions = '/profil/yetkilerim';
  static const consents = '/profil/onaylar'; // GET/POST
  static const consentTexts = '/onay-metinleri';
  static const reportCard = '/karnem';

  // Bildirim / destek / anket / değerlendirme
  static const notifications = '/bildirimlerim';
  static String notificationRead(String id) => '/bildirimlerim/$id/okundu'; // POST 204 [yayında değil]
  static const notificationsRead = '/bildirimlerim/okundu'; // POST {bildirimIdler: []} (boş = tüm okunmamışlar) 204 [yayında değil]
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
  static const rate = '/degerlendirme';
  static String ratingLike(String id) => '/degerlendirme/$id/begen';
  static String ratingReport(String id) => '/degerlendirme/$id/bildir';
  static String ratings(String targetType, String targetId) => '/degerlendirme/$targetType/$targetId';
  static String myRating(String targetType, String targetId) => '/degerlendirme/$targetType/$targetId/hakkim';
  static const myRatings = '/degerlendirmelerim';
  static const favoriteToggle = '/favori';
  static const favorites = '/favorilerim';

  // Katalog (herkese açık)
  static const facilities = '/tesisler';
  static const facilitiesNearby = '/tesisler/yakinimda'; // ?enlem=&boylam=&yaricapKm=&sayfa=&boyut= → sayfalı + uzaklikMetre [yayında değil]
  static String facility(String slug) => '/tesisler/$slug';
  static String facilityServices(String id) => '/tesisler/$id/hizmetler';
  static const sportBranches = '/spor-dallari';
  static const categories = '/kategoriler';
  static const programs = '/programlar';
  static String program(String id) => '/programlar/$id';
  static String programBySlug(String slug) => '/programlar/slug/$slug';
  static String programLessons(String id) => '/programlar/$id/dersler';
  static String programCalendar(String id) => '/programlar/$id/takvim';
  static String programConditions(String id) => '/programlar/$id/sartlar'; // ?cocukId= → KatilimSartlariDto (beyanlar, belge, veli kaydı)
  static const calendar = '/takvim';
  static const terms = '/donemler';
  static String trainer(String id) => '/egitmenler/$id';
  static const priceCalc = '/fiyat/hesapla';

  // Rezervasyon (sepet) / kayıtlar / bekleme / telafi / iade
  static const cart = '/rezervasyon'; // GET SepetDto (rezervasyonBitis, sunucuZamani), POST yer tut, DELETE boşalt (204) [rezervasyonBitis/sunucuZamani/DELETE yayında değil]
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
  static const waitlistOffers = '/bekleme-teklifleri';
  static String waitlistAccept(String id) => '/bekleme-teklifleri/$id/kabul';
  static String waitlistReject(String id) => '/bekleme-teklifleri/$id/red';
  static const makeupRequests = '/telafi/taleplerim';
  static const makeupRequest = '/telafi/talep';
  static String makeupCancel(String id) => '/telafi/$id/iptal';
  static const refundRequests = '/iade/taleplerim';
  static String refundCalc(String registrationId) => '/iade/hesapla/$registrationId';
  static const refundRequest = '/iade/talep';

  // Ödeme / bakiye / kupon / indirim / dosya
  static const paymentStart = '/odeme/baslat'; // {kayitId, redirectUri, kart, taksitSayisi} → OdemeBaslatSonucu
  static const paymentSummary = '/odeme/taksit-secenekleri'; // ?kayitId= → {hizmetBedeli, …}; taksit kullanılmaz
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
  static const discountDefinitions = '/indirim/tanimlar';
  static const discountApply = '/indirim/basvur';
  static const fileUpload = '/dosya/yukle';
  static String fileComplete(String id) => '/dosya/$id/tamamla';
  static String file(String id) => '/dosya/$id';
  static const myFiles = '/dosya/belgelerim';

  // Dijital üye kartı
  static const cardCode = '/kartim/kod'; // POST → {kod, kisaKod, gecerlilik, sunucuZamani} [yayında değil]

  /// Herkese açık medya (`medya/{id}/icerik`, oturumsuz): süreli imzalı adrese 302 verir. Görsel bileşenleri Dio'dan
  /// geçmediği için tam adres döner.
  static String mediaUrl(String id) => '${ApiConfig.liveBaseUrl}/medya/${Uri.encodeComponent(id)}/icerik';

  // Fırsatlar (web sitesiyle aynı uçlar; konum yalnız mesafe için, saklanmaz)
  static const opportunities = '/firsatlar'; // ?kategori=&siralama=ONERILEN|BITIS|YENI|YAKIN&enlem=&boylam=&sayfa=&boyut= → sayfalı FirsatOzeti
  static const opportunityCategories = '/firsatlar/kategoriler'; // → [{kategori, firsatSayisi}]
  static String opportunity(String id) => '/firsatlar/$id'; // ?enlem=&boylam= → FirsatDetayi (uygunluk oturumla)
  static String opportunityClaim(String id) => '/firsatlar/$id/talep'; // POST, Idempotency-Key → FirsatTalebiSonucu
  // Kasada okutma (KASADA_QR, karar 0010): POST {f, y, k} ya da kısa kodla {k} → FirsatKullanimSonucu.
  // KASADA_QR fırsatta `talep` 422 firsat.qr_ile_kullanilir döner.
  static const opportunityRedeem = '/firsatlar/okut';
  static const myOpportunities = '/firsatlarim'; // ?durum=AKTIF|KULLANILDI|SURESI_DOLDU&sayfa=&boyut= → sayfalı FirsatimOzeti

  // BU'AN görevleri (puan Bursa Hesabı cüzdanına yazılır; bakiye, pazar, lig ve rozet bu API'de yok)
  static const buanTasks = '/buan/gorevler'; // → [BuanGorevGorunumu] (oturumla kişi durumu dolar)
  static String buanTaskComplete(String code) => '/buan/gorevler/$code/tamamla'; // POST {metin?} → GorevTamamlamaSonucu
  static const buanInviteLink = '/buan/davet-baglantim'; // → DavetBaglantisi {kod, baglanti, eslesen, tamamlanan, kazanilanPuan}
  static const facilityCheckIn = '/tesis-girisi'; // POST {tesisId, kod, enlem, boylam, dogruluk} → TesisGirisiSonucu
  static const buanMyTasks = '/buan/gorevlerim'; // ?sayfa=&boyut= → sayfalı GorevlerimSatiri
  static const buanMobileStatus = '/buan/mobil-durumu'; // oturumsuz → {etkin}
  static const buanSteps = '/buan/adim'; // POST {tarih, adimSayisi, cihazKimligi, kaynak} (mobil kanal) → kazanım
  static const buanAppLogin = '/buan/uygulama-girisi'; // POST {cihazKimligi} (mobil kanal), günde bir
  // Kazanım kutlaması (web ile ortak "görüldü" damgası): GET → {ogeler[], toplamPuan, sonAn, seri}; POST {an} → 204
  static const buanCelebrations = '/buan/kutlamalar';
  static const buanCelebrationsSeen = '/buan/kutlamalar/goruldu';
  // Hediye pazarı (katalog ve talep Bursa Hesabı'nda; GK aracı). Kapalıyken 503 hediye.kapali.
  static const giftMarket = '/hediye-pazari'; // oturumsuz → {etkin}
  static const gifts = '/hediyeler'; // → [HediyeKarti] (uygunluk kişiye göre)
  static String gift(String id) => '/hediyeler/$id'; // → HediyeKarti
  static String giftBuy(String id) => '/hediyeler/$id/al'; // POST {teslimAdresi?} + Idempotency-Key → HediyeAlimSonucu
  static const giftBalance = '/hediye-bakiyem'; // → {bakiye, rezerve, harcanabilir}
  static const myGifts = '/hediyelerim'; // ?sayfa=&boyut= → sayfalı HediyeTalebiGorunumu
  static const myPoints = '/puanlarim'; // ?sayfa=&boyut= → PuanlarimSonucu (BU'AN + program tamamlama; bakiye yok)

  // İçerik / dil
  static const homeContent = '/icerik/anasayfa';
  static const news = '/icerik/haberler';
  static const announcements = '/icerik/duyurular';
  static const contentCategories = '/icerik/kategoriler';
  static String page(String slug) => '/icerik/sayfa/$slug';
  static String menu(String location) => '/icerik/menu/$location';
  static const theme = '/tema';
  static const languages = '/diller';
  static const activeLanguage = '/aktif-dil';
  static const dictionary = '/aktif-dil/sozluk';
  static String text(String key) => '/aktif-dil/metin/$key';
  static const captchaConfig = '/captcha/client-ayari';
}
