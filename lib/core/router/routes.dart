import '../network/gift_market_flag.dart';
import '../network/live_features.dart';

/// Uygulamadaki tüm yol (path) sabitleri. Özellikler arası gezinme
/// yalnız bu sabitlerle yapılır: `context.push(Routes.opportunity(id))`.
abstract final class Routes {
  // A · Giriş akışı
  static const splash = '/splash';
  static const appearance = '/gorunum-secimi'; // ilk açılış: Normal / Kolay görünüm
  static const appearanceChange = '$appearance?kaynak=ayarlar'; // Ayarlar › Ekran görünümü (geri + Kaydet)
  static const onboarding = '/onboarding';
  static const welcome = '/welcome';
  static const interests = '/interests';
  static const register = '/register'; // ?ref=DAVETKODU
  static const login = '/login';
  static const summit = '/summit';
  static const permissions = '/permissions';
  static const prePermission = '/izin-oncesi'; // bildirim ön-izin açıklaması
  static const firstDay = '/ilk-gun'; // kayıt sonrası ilk gün kontrol listesi
  static String registerWithReferral(String code) => '$register?ref=${Uri.encodeQueryComponent(code)}';

  // Sekmeler (alt navigasyon)
  static const home = '/kesfet';
  static const opportunities = '/firsatlar';
  static const card = '/kartim';
  static const buan = '/buan';
  static const profile = '/profil';

  // B · Keşfet (tam ekran)
  static const search = '/arama';
  static const notifications = '/bildirimler';
  static String story(String id) => '/hikaye/$id';

  // İçerik (CMS): haber/duyuru listesi, içerik sayfası (haber, duyuru, kurumsal sayfa), sıkça sorulan sorular
  static const news = '/haberler';
  static const announcements = '/haberler?tur=duyuru';
  static String content(String slug) => '/icerik/${Uri.encodeComponent(slug)}';
  static const faq = '/sss';
  static String faqQuestion(String id) => '$faq?soru=${Uri.encodeQueryComponent(id)}';

  // C · Fırsatlar
  static const myOpportunities = '/firsatlar/cuzdan'; // sekme içinde
  static String opportunity(String id) => '/firsat/$id';
  static String opportunityClaimed(String id) => '/firsat/$id/yakalandi';

  /// Sitedeki adresle açılan fırsat detayı (`/firsatlar/{slug}`: bildirim, favori, içerik bağlantısı).
  static String opportunityBySlug(String slug) => '/firsat/adres/${Uri.encodeComponent(slug)}';

  // D · Kartım
  static const qrScan = '/qr-okut';
  static const turnstile = '/kartim/turnike'; // tam ekran QR + kısa kod (gişe modu)

  // E · BUAN (sekme içinde: pazar, lig, rozetler, geçmiş; diğerleri tam ekran)
  static const market = '/buan/pazar';
  static String reward(String id) => '/buan/pazar/$id';
  static const myGifts = '/buan/hediyelerim';
  static const league = '/buan/lig';
  static const badges = '/buan/rozetler';
  static const history = '/buan/gecmis';
  static const dailySpin = '/buan/sans';
  static const watchEarn = '/buan/izle';
  static String watchEarnFor(String taskId) => '$watchEarn?gorev=${Uri.encodeQueryComponent(taskId)}';
  static const steps = '/buan/adim';
  static const quiz = '/buan/quiz';
  static String quizFor(String taskId) => '$quiz?gorev=${Uri.encodeQueryComponent(taskId)}';
  static const invite = '/buan/davet';
  static const photoReport = '/buan/cek';
  static String photoReportFor(String taskId) => '$photoReport?gorev=${Uri.encodeQueryComponent(taskId)}';
  static String task(String id) => '/buan/gorev/$id'; // genel görev detayı (takip et, gönül dostu, BİKO…)

  // F · Oyunlar (Keşfet sekmesi içinde)
  static const games = '/kesfet/oyunlar';

  // G · Etkinlik & Keşif
  static const events = '/kesfet/etkinlikler'; // sekme içinde
  static const map = '/kesfet/harita'; // sekme içinde
  static const youthCenters = '/kesfet/genclik-merkezleri'; // sekme içinde, yakından uzağa liste
  static String event(String id) => '/etkinlik/$id';
  static String place(String id) => '/yer/$id';
  static const calendar = '/takvim'; // genel takvim (`GET takvim`), tam ekran

  // H · Hizmetler
  static const pools = '/kesfet/havuzlar'; // sekme içinde
  static const sportsSchools = '/kesfet/spor-okullari'; // sekme içinde
  static const tennis = '$sportsSchools?sekme=tenis'; // Tenis sayfası (Spor Okulları'nda sekme yok)
  static String trainingBranch(String slug) => '/brans/${Uri.encodeComponent(slug)}'; // antrenman branşı (web /branslar/{slug})
  static String sessions(String itemId) => '/seans/$itemId';
  // Sekme içinde, proje sayfası; [facility] → o tesis seçili açılır.
  static String project(String slug, {String? facility}) =>
      '/kesfet/projeler/${Uri.encodeComponent(slug)}${facility == null ? '' : '?tesis=${Uri.encodeComponent(facility)}'}';
  static const purchase = '/satin-al'; // tek kayıt: rezerv sayacı + ödeme özeti
  static const payment = '/odeme'; // kart bilgileri + 3D Secure (extra: PaymentRequest)
  static String apply(String programId) => '/basvuru/$programId'; // extra: ApplicationFormArgs
  static const applications = '/profil/basvurularim'; // sekme içinde

  // I · Profil
  static const settings = '/profil/ayarlar';
  static const discounts = '/profil/indirim';
  static const children = '/profil/cocuk';
  // B4 · Veli: çocuğun detayı (özet, cihazlar, çıkış istekleri, izinler, PIN); `extra`: ChildDetailArgs. `children`
  // önekiyle başlar: korumalı, çocuk oturumunda kapalı (ChildAccessPolicy).
  static String childDetail(String childId) => '/profil/cocuk/${Uri.encodeComponent(childId)}';
  // `COCUK_*` bildirimleri (`/hesabim/cocuk`): Çocuklarım; tek çocuk varsa doğrudan onun ekranı açılır.
  static const childrenFromNotification = '/profil/cocuk?bildirim=1';
  static const documents = '/profil/belgelerim'; // ?kisi={cocukId}&tur={belgeTipi}: başvurudan gelince seçili
  static const coupons = '/profil/kuponlar'; // sekme içinde
  static const support = '/profil/destek';
  static const supportLegal = '$support?bolum=yasal'; // Destek, "Yasal metinler ve hesap silme" bölümü açık
  static String supportTicket(String id) => '$support/$id'; // talep detayı ve yazışma
  static const myInterests = '/profil/ilgi-alanlarim'; // kayıtta seçilen ilgi alanları (görüntüle / değiştir)
  static const favorites = '/profil/favorilerim'; // favori tesis, program, fırsat, eğitmen, branş (web hesabim/favoriler)

  /// Favorilerim'in bir tür sekmesi açık (`?tur=firsat`; sitedeki `/hesabim/favoriler?tur=` değeri).
  static String favoritesTab(String tur) => '$favorites?tur=${Uri.encodeQueryComponent(tur)}';
  static const dues = '/profil/aidatlarim'; // sporcu aidatları (web hesabim/aidatlar)
  static const activeSessions = '/profil/oturumlar'; // Ayarlar › Açık oturumlar
  static const ratings = '/profil/degerlendirmelerim';
  static const consents = '/profil/onaylarim'; // Ayarlar › Onaylarım; ?donus=1: başvurudan, bitince true ile kapanır
  static const points = '/profil/puanlarim'; // BU'AN + program tamamlama puanları (tam ekran)
  static const pointMovements = '/profil/puan-hareketleri'; // Bursa Hesabı puan hareketleri (tam ekran)

  // Firma paneli (iş ortağı yetkilisi; tam ekran). Davet bağlantısı sitedekiyle aynı: `/firma/davet#k=<kod>`.
  static const firmPanel = '/firma';
  static String firmPanelOf(String firmId) => '$firmPanel?id=${Uri.encodeQueryComponent(firmId)}';
  static const firmInvite = '/firma/davet';
  static String firmInviteWithCode(String code) => '$firmInvite?k=${Uri.encodeQueryComponent(code)}';
  static String firmQr(String firmId, String offerId) =>
      '/firma/${Uri.encodeComponent(firmId)}/qr/${Uri.encodeComponent(offerId)}';

  static const surveys = '/profil/anketler'; // program memnuniyet anketleri (tam ekran)
  static String survey(String id) => '$surveys/$id'; // anket formu; id = gönderim kimliği
  static const deleteRequested = '/profil/hesap-silme-talebi'; // KVKK talep sonucu
  static const reportCard = '/profil/karnem'; // öncelik puanı karnesi (yalnız canlı)
  static const examResults = '/profil/sinav-sonuclarim'; // sınav sonuçları (web hesabim/sinav-sonuclari; yalnız canlı)
  static String examResult(String id) => '$examResults/${Uri.encodeComponent(id)}';
  static const qualifications = '/profil/niteliklerim'; // Bursa Hesabı nitelik başvuruları (yalnız canlı)

  // Çocuk profili: kapalı ekrana doğrudan gelindi (`?izin=OYUN`: bölüm kapalı; yoksa veliye ait). Bkz. ChildAccessPolicy.
  static const childBlocked = '/cocuk-profili/kapali';
  // Çocuğun çıkışı: velinin PIN'i ya da "Velimden iste" (cikisOnayiGerekli). Korumalı değil: çıkış onaylanınca oturum
  // kapanırken yönlendirici karşılamaya atmasın; ekran kendisi girişe gider.
  static const childSignOut = '/cocuk-profili/cikis';
  // B3 · "Çocuk profili kur": çocuğun cihazı veliden aldığı kodla ya da QR'la bağlanır (giriş ekranından; korumalı değil,
  // oturum açıksa ekran önce çıkışı gösterir).
  static const childSetup = '/cocuk-profili/kur';
  // B3 · Veli: çocuğa cihaz bağla (kod + QR) ya da `?mod=ata` "Bu cihazı çocuğa ata". `children` önekiyle başlar:
  // korumalıdır, çocuk oturumunda kapalıdır (ChildAccessPolicy).
  static const childDeviceLinkPattern = '/profil/cocuk-bagla/:id';
  // `?ad=` çocuğun adı (başlık "{ad} için cihaz bağla"); yalnız görünüm içindir.
  static String childDeviceLink(String childId, {bool assign = false, String? name}) {
    final query = {if (assign) 'mod': 'ata', if (name != null && name.trim().isNotEmpty) 'ad': name.trim()};
    final path = '/profil/cocuk-bagla/${Uri.encodeComponent(childId)}';
    return query.isEmpty ? path : '$path?${Uri(queryParameters: query).query}';
  }

  // Deep link
  static const inviteDeepLink = '/davet/:code';

  /// Canlı sistemde karşılığı olmayan sekme kökleri: alt navigasyonda çizilmez, yolları Keşfet'e döner (mock veri ve
  /// "Yakında" sayfası yok). Canlı uçlara bağlı Fırsatlar ve BU'AN ([LiveFeatures]) listede yer almaz.
  static List<String> get liveUnavailableTabs => [
    if (!LiveFeatures.on(LiveDomain.opportunities)) opportunities,
    if (!LiveFeatures.on(LiveDomain.buan)) buan,
  ];

  /// BU'AN'ın canlıda karşılığı olmayan alt ekranları: yalnız Pazar (hediye pazarı kapalıyken). Kazan listesi, Günlük
  /// Şans, İzle Kazan (`…/izleme`), Cevapla Kazan (`…/yarisma`), Çek / Fikrin ile Kazan (`…/tamamla` + `BUAN_FOTOGRAF`),
  /// geçmiş ve genel görev detayı `buan/gorevler*`, Lig `buan/lig`, Rozetler `buan/rozetler` uçlarıyla çalışır
  /// (11 Ara 2026). Görev ekranı uç kapalıysa ya da görev yoksa Kazan'a döner (`LeaveWhenUnavailable`).
  static const buanLiveUnavailable = <String>[market];

  /// Canlıda karşılığı olmayan yollar: Keşfet'e döner. `/firsat` hem `/firsatlar/**` hem `/firsat/{id}/**` yollarını
  /// kapsar. Harita canlıda tesis koordinatlarından çizilir (`LiveMapService`), oyunlar cihazda oynanır
  /// (`LiveGamesService`), hikâyeler canlı içerikten üretilir (`LiveStoryService`): listede değiller.
  static List<String> get liveUnavailablePrefixes => [
    if (!LiveFeatures.on(LiveDomain.opportunities)) '/firsat',
    if (!LiveFeatures.on(LiveDomain.buan)) buan,
    // Hediye pazarı canlıda `hediye-pazari` açıksa çalışır (GiftMarketFlag); kapalıyken Pazar ve Hediyelerim.
    if (LiveFeatures.on(LiveDomain.buan) && !GiftMarketFlag.enabled.value) ...[...buanLiveUnavailable, myGifts],
  ];

  /// Canlı modda [location] karşılığı olmayan bir bölüm mü?
  static bool isLiveUnavailable(String location) => liveUnavailablePrefixes.any(location.startsWith);

  /// Oturum gerektiren yollar (misafir → karşılama ekranı).
  static const protectedPrefixes = <String>[
    myOpportunities,
    qrScan,
    turnstile,
    firstDay,
    deleteRequested,
    purchase,
    payment,
    // Başvuru formu (`Routes.apply`): katılımcı (kendisi / çocukları) hesaptan gelir; uygulama içi girişler zaten
    // AuthGate'ten geçer, bu kural bağlantıyla doğrudan açılışı da kapatır.
    '/basvuru/',
    applications,
    settings,
    discounts,
    children,
    documents,
    coupons,
    support,
    surveys,
    points,
    pointMovements,
    firmPanel, // `/firma/**`: panel, QR ve davet
    activeSessions,
    ratings,
    consents,
    reportCard,
    examResults,
    qualifications,
    myInterests,
    favorites,
    dues,
    history,
    dailySpin,
    watchEarn,
    steps,
    quiz,
    invite,
    photoReport,
    // Hediye pazarı bakiye/takas uçları oturum ister (`hediye-pazari/*`).
    market,
    myGifts,
    '/buan/gorev/',
  ];

  static bool isProtected(String location) {
    if (RegExp(r'^/firsat/[^/]+/yakalandi').hasMatch(location)) return true;
    return protectedPrefixes.any(location.startsWith);
  }
}
