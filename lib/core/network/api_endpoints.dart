/// Tüm API (ve dış servis) adresleri YALNIZCA bu dosyada tutulur.
/// Başka hiçbir dosyada URL string'i bulunmaz.
library;

part 'live_endpoints.dart';

enum AppEnv { dev, staging, prod }

/// Veri kaynagi: `--dart-define=BACKEND=mock|local|live`.
/// - mock  -> assets/mock/*.json (varsayilan)
/// - local -> depo ici .NET backend (mock sozlesmesi birebir), `API_BASE` ile adres
/// - live  -> genclik.bursa.bel.tr (zarfsiz, Turkce uclar; bkz. [LiveEndpoints]).
///   Eslenmemis alanlar (BUAN, Firsatlar...) canli modda da mock'tan surer.
enum ApiBackend { mock, local, live }

class ApiConfig {
  ApiConfig._();

  /// `--dart-define=ENV=prod` ile değiştirilir (bkz. bootstrap).
  static AppEnv env = AppEnv.dev;

  static ApiBackend backend = ApiBackend.mock;
  static bool get isLive => backend == ApiBackend.live;

  /// Canlıda karşılığı olmayan bölümlerin "Yakında" yer tutucuları (Keşfet kartları ve rozetleri, Fırsatlar / BUAN
  /// sekmeleri, harita fırsat katmanı, bildirimlerde "Kazan"). Karar (3 Ara 2026): varsayılan "gizle"; canlıda bu
  /// bölümler hiç çizilmez. Göstermek için `--dart-define=YAKINDA=true`. Testte değiştirilebilir.
  static bool showComingSoon = const bool.fromEnvironment('YAKINDA');

  /// Canlıda yer tutucu gizli mi (mock / yerel modda her şey zaten çizilir).
  static bool get hideComingSoon => isLive && !showComingSoon;

  /// Canli API (test donemi tek alan; uretimde bbbgenclikkulubu.com).
  /// `--dart-define=LIVE_API_BASE=...` ile degistirilebilir.
  static const String _liveBaseOverride = String.fromEnvironment('LIVE_API_BASE');
  static String get liveBaseUrl => _liveBaseOverride.isNotEmpty ? _liveBaseOverride : '$liveSiteUrl/api/v1';

  /// Canlı web sitesi (vatandaş sitesi): API tabanı, paylaşım bağlantıları, OIDC / ödeme dönüşleri hep buradan.
  /// Üretim alanı için `--dart-define=LIVE_SITE=https://…` (sunucuda `MerkeziKimlik:RedirectUri` =
  /// `{LIVE_SITE}/giris/donus`).
  static const liveSiteUrl = String.fromEnvironment('LIVE_SITE', defaultValue: 'https://genclik.bursa.bel.tr');

  /// Bursa Hesabı (OIDC) girişinden dönüş adresi — backend `MerkeziKimlik:RedirectUri` ile birebir. Giriş uygulama içi
  /// pencerede yapılır; pencere bu adrese gidişi sayfa yüklenmeden yakalar (App Link / Universal Link gerekmez).
  static const oidcReturnUrl = '$liveSiteUrl/giris/donus';

  /// Mobil kanal girişinin dönüşü (`baslat {mobil:true}`) — backend `MerkeziKimlik:MobilRedirectUri` ile birebir.
  /// Bu yoldan açılan oturumun token'ı `kanal=MOBIL` taşır (BU'AN adım ve uygulama girişi yalnız onu kabul eder).
  static const oidcMobileReturnUrl = '$liveSiteUrl/uygulama/giris-donus';

  /// Sanal POS dönüşü (canlı `odeme/baslat {redirectUri}`, sitenin gönderdiğiyle aynı): API sonuna deneme numarasını
  /// ekler, banka 3D web görünümünde `/odeme/donus/{no}` sitesine döner (site sonucu API'ye iletir). Uygulama bu
  /// adrese gidişi DURDURMAZ: dursaydı bankanın sonucu API'ye hiç ulaşmazdı.
  static const paymentReturnUrl = '$liveSiteUrl/odeme/donus';

  /// Uzaktan en düşük sürüm / bakım dosyası: sitenin kökünde statik dosya (`/api/v1` altında DEĞİL; web'de
  /// `panel/site/public/mobil/surum.json`). Sözleşme: docs/canliya-gecis/mobil/surum.json. Yoksa (404) ya da
  /// okunamazsa açılış varsayılanla sürer (bkz. LiveAppService.config).
  static const mobileVersionUrl = '$liveSiteUrl/mobil/surum.json';

  /// Bursa Hesabı (merkezi kimlik) alanı. Uygulama buraya yalnız giriş ve üyelik için, uygulama içi pencerede gider;
  /// diğer her iş Gençlik Kulübü API'siyle yapılır. İçerikten gelen bağlantı bu alana aitse dışarıda açılmaz.
  static const bursaHesapHost = 'hesap.bursa.bel.tr';

  static bool isBursaHesap(Uri uri) => uri.host == bursaHesapHost || uri.host.endsWith('.$bursaHesapHost');

  /// Geliştirme override'ı: `--dart-define=API_BASE=http://localhost:5180/api/v1`
  /// (yerel .NET backend, bkz. docs/BACKEND.md). Android emülatöründe `10.0.2.2`.
  static const String _apiBaseOverride = String.fromEnvironment('API_BASE');

  // TODO(varsayım): Alan adları henüz belli değil; ORNEK yer tutucusu backend ekibince değiştirilecek.
  static String get baseUrl => _apiBaseOverride.isNotEmpty
      ? _apiBaseOverride
      : switch (env) {
          AppEnv.dev => 'https://dev-api.ORNEK.bursa.bel.tr/api/v1',
          AppEnv.staging => 'https://test-api.ORNEK.bursa.bel.tr/api/v1',
          AppEnv.prod => 'https://api.ORNEK.bursa.bel.tr/api/v1',
        };

  /// Davet / paylaşım deep link tabanı: `{deepLinkBase}/davet/{kod}`, `/firsat/{id}`, `/etkinlik/{id}`.
  static String get deepLinkBase => switch (env) {
    AppEnv.dev => 'https://dev-genclik.ORNEK.bursa.bel.tr',
    AppEnv.staging => 'https://test-genclik.ORNEK.bursa.bel.tr',
    AppEnv.prod => 'https://genclik.ORNEK.bursa.bel.tr',
  };

  /// Harita karo şablonu (flutter_map). TODO(varsayım): kurumsal vektör karo sunucusu gelince değişecek.
  static const mapTileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const mapUserAgentPackage = 'com.bbb_genclik_kulubu_app';

  /// Destek / yasal metinler için dış sayfa yoksa uygulama içi gösterilir.
  static const supportPhone = 'tel:153';

  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 20);

  /// true → istekler `assets/mock/*.json` dosyalarından yanıtlanır (bkz. MockInterceptor).
  static bool useMock = true;

  /// Mock modunda yapay gecikme (skeleton durumlarını görebilmek için).
  static Duration mockLatency = const Duration(milliseconds: 450);
}

class ApiEndpoints {
  ApiEndpoints._();

  // Auth
  static const login = '/auth/login';
  static const register = '/auth/register';
  static const verifyOtp = '/auth/otp/verify';
  static const resendOtp = '/auth/otp/resend';
  static const verifyMernis = '/auth/mernis/verify';
  static const refreshToken = '/auth/refresh';
  static const forgotPassword = '/auth/password/forgot';
  static const changePassword = '/auth/password/change';
  static const logout = '/auth/logout';
  static const sendOtp = '/auth/otp/send'; // kayıtta ilk SMS kodu
  static const biometricLogin = '/auth/biometric'; // cihaz anahtarıyla giriş (Face ID / parmak izi)
  static const parentConsent = '/auth/parent-consent'; // 16–17 yaş veli onay bağlantısı
  static const firstDay = '/auth/first-day'; // kayıt sonrası "İlk günün" görev listesi

  // Profil
  static const me = '/users/me';
  static const meStats = '/users/me/stats';
  static const updateContact = '/users/me/contact';
  static const verifyContact = '/users/me/contact/verify'; // {challengeId, code}
  static const preferences = '/users/me/preferences';
  static const interests = '/users/me/interests';
  static const interestOptions = '/interests';
  static const discountTypes = '/discount-types';
  static const discounts = '/users/me/discounts';
  static String discountDocument(String id) => '/users/me/discounts/$id/document';
  static const children = '/users/me/children';
  static const deleteAccount = '/users/me/delete-request';
  static const digitalCard = '/users/me/card'; // dinamik QR token + 4 haneli kod
  static const digitalCardToken = '/users/me/card/token'; // 30 sn'lik dönen token
  static const meAvatar = '/users/me/avatar'; // çok parçalı profil fotoğrafı yükleme

  // İçerik
  static const home = '/home'; // banner, story, kısayollar, öneriler (tek çağrı)
  static const stories = '/stories';
  static String storyDetail(String id) => '/stories/$id';
  static String storySeen(String id) => '/stories/$id/seen';
  static const search = '/search';
  static const searchPopular = '/search/popular';
  static const notifications = '/notifications';
  static const notificationsReadAll = '/notifications/read-all';

  // Fırsatlar
  static const opportunities = '/opportunities';
  static const opportunityCategories = '/opportunities/categories';
  static String opportunityDetail(String id) => '/opportunities/$id';
  static String claimOpportunity(String id) => '/opportunities/$id/claim';
  static String favoriteOpportunity(String id) => '/opportunities/$id/favorite';
  static const myOpportunities = '/opportunities/mine';

  // Etkinlikler & Yerler
  static const events = '/events';
  static String eventDetail(String id) => '/events/$id';
  static String applyEvent(String id) => '/events/$id/apply';
  static const places = '/places';
  static const placesNearby = '/places/nearby';
  static String placeDetail(String id) => '/places/$id';
  static const mapPins = '/map/pins'; // ?layer=places|events|opportunities&bbox=
  static const facilities = '/facilities'; // gençlik merkezleri + spor tesisleri
  /// Yol tarifi (url_launcher, harici uygulama). `{lat}` / `{lng}` yer tutucuları doldurulur.
  /// TODO(varsayım): Google Maps evrensel bağlantısı; kurum tercihi (Apple/Yandex) netleşince değişebilir.
  static const directionsUrlTemplate = 'https://www.google.com/maps/dir/?api=1&destination={lat},{lng}';
  /// Paylaşım bağlantısı. Canlı: sitede etkinlik detay sayfası yok → herkese açık etkinlik listesi
  /// (`/etkinlikler`; paylaşım metni etkinlik adını taşır). Mock/yerel: uygulama deep link'i.
  static String eventShareLink(String id) =>
      ApiConfig.isLive ? '${ApiConfig.liveSiteUrl}/etkinlikler' : '${ApiConfig.deepLinkBase}/etkinlik/$id';

  // Hizmetler (Havuz / Spor Okulu / Tenis)
  static const serviceGroups = '/services/groups';
  static const pools = '/services/pools';
  static const sportsBranches = '/services/sports-branches';
  static const tennisProducts = '/services/tennis-products';
  static String serviceItems(String facilityId) => '/services/facilities/$facilityId/items';
  static String sessions(String itemId) => '/services/items/$itemId/sessions'; // ?from=&to=
  static String waitlistSession(String itemId) => '/services/items/$itemId/waitlist'; // POST {sessionId}
  static String programApplication(String itemId) => '/services/items/$itemId/application'; // grup, form, onay, katılımcılar
  static String programConditions(String itemId, String participantId) => '/services/items/$itemId/conditions/$participantId';
  static const cart = '/cart';
  static const cartHold = '/cart/hold'; // 5 dk kontenjan rezervasyonu
  static String cartItem(String id) => '/cart/items/$id';
  static const checkout = '/cart/checkout';
  static const applications = '/applications';
  static String cancelApplication(String id) => '/applications/$id/cancel';
  static String payApplication(String id) => '/applications/$id/pay'; // ödeme bekleyen kaydın ödemesi
  static String applicationTicket(String id) => '/applications/$id/ticket'; // giriş QR'ı (süreli)
  static const coupons = '/coupons';
  static const couponMovements = '/coupons/movements';

  // BUAN
  static const buanWallet = '/buan/wallet';
  static const buanLevel = '/buan/level';
  static const buanTasks = '/buan/tasks';
  static String completeTask(String id) => '/buan/tasks/$id/complete';
  static const buanTransactions = '/buan/transactions';
  static const buanPoints = '/buan/points'; // ?page= → PointsPage (Puanlarım)
  static const buanRewards = '/buan/rewards';
  static String rewardDetail(String id) => '/buan/rewards/$id';
  static String redeemReward(String id) => '/buan/rewards/$id/redeem';
  static const myGifts = '/buan/gifts'; // ?page= → MyGiftsPage (Hediyelerim)
  static const leaderboard = '/buan/leaderboard'; // ?scope=global|district|friends
  static const leagueSummary = '/buan/leaderboard/me';
  static const badges = '/buan/badges';
  static const streak = '/buan/streak';
  static const dailySpin = '/buan/daily-spin';
  static const qrCheckIn = '/buan/qr-checkin';
  static const steps = '/buan/steps';
  static const watchVideo = '/buan/videos/current';
  static String videoProgress(String id) => '/buan/videos/$id/progress';
  static String videoComplete(String id) => '/buan/videos/$id/complete';
  static const referral = '/buan/referral';
  static const quizActive = '/buan/quizzes/active';
  static String quizAnswer(String id) => '/buan/quizzes/$id/answers';

  // Katılım
  static const surveys = '/surveys';
  static String survey(String id) => '/surveys/$id';
  static String submitSurvey(String id) => '/surveys/$id/answers';
  static const ideas = '/ideas';
  static const photoReports = '/photo-reports';
  static const support = '/support/tickets';
  static String supportTicket(String id) => '/support/tickets/$id';
  static String supportTicketMessages(String id) => '/support/tickets/$id/messages';
  static const faq = '/support/faq';
  static const games = '/games';
  static const gameTournament = '/games/tournament/current';
  static String submitGameScore(String id) => '/games/$id/score';
  static const photoReportTypes = '/photo-reports/types'; // tür + kategori + ödül (panel)
  static const myPhotoReports = '/photo-reports/mine'; // moderasyon durumlu gönderilerim
  static const whatsappShare = 'https://wa.me/?text='; // davet paylaşımı (dış uygulama)

  // Sistem
  static const appConfig = '/app/config'; // min sürüm, bakım modu, feature flag, metinler
  static const legalTexts = '/app/legal';
  static String legalText(String key) => '/app/legal/$key';
  static const deviceToken = '/devices/token';
  // TODO(varsayım): BİKO (Bursa İstihdam Koordinasyon Ofisi) dış sitesi; kurumsal adres netleşince değişebilir.
  static const bikoUrl = 'https://biko.bursa.bel.tr'; // BİKO ile Staj / İş görevi (url_launcher, dış tarayıcı)
}
