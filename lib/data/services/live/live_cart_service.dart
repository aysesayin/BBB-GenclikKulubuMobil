import 'dart:io' show HttpDate, HttpHeaders;

import 'package:dio/dio.dart' show Headers;

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/application_details.dart';
import '../../models/services/benefits.dart';
import '../../models/services/cart.dart';
import '../../models/services/program_application.dart';
import '../../models/services/program_extras.dart';
import '../cart_service.dart';
import 'live_document_uploader.dart';
import 'live_payment_service.dart';
import 'mappers/application_detail_mappers.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/registration_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı "rezervasyon" (iç adı sepet): yer tut → onayla → ödeme hazırlığı (kart ekranı ödemeyi başlatır).
/// Mobil `itemId` = program GUID, `participantId` = vatandaş (kendisi) ya da çocuk GUID.
///
/// Servis uygulama boyunca tektir; hesaba bağlı bilgi önbellekte tutulmaz ya da sahibine göre kullanılır
/// (çıkıp başka hesapla girilince önceki hesabın kimliği ve yer tutma süresi kullanılmaz).
class LiveCartService extends CartService {
  /// [currentUserId]: oturumdaki kişinin kimliği (`profil.id`, girişte oturuma yazılır); misafirde null.
  /// [now]: cihaz saati; sunucu saati rezervasyon yanıtlarının `Date` başlığından buna göre kurulur.
  LiveCartService(
    super.live, {
    DateTime Function()? now,
    String? Function()? currentUserId,
    LiveDocumentUploader? uploader,
  }) : _live = live,
       _now = now ?? DateTime.now,
       _currentUserId = currentUserId ?? _noUser,
       _uploader = uploader ?? LiveDocumentUploader(live);

  static String? _noUser() => null;

  final DioClient _live;
  final DateTime Function() _now;
  final String? Function() _currentUserId;

  /// İstenen belge yüklemesi (`varlikTipi=KAYIT`).
  final LiveDocumentUploader _uploader;

  /// `SepetDto.rezervasyonBitis` yoksa (eski sunucu) son yer tutma yanıtındaki bitiş kullanılır; yalnız aynı hesapta.
  DateTime? _lastExpiry;
  String? _lastExpiryOwner;

  /// Sunucu saati − cihaz saati (son okunan `Date` başlığından); hiç okunamadıysa null → cihaz saati.
  Duration? _clockOffset;

  /// TODO(varsayım): rezervasyon süresi `KayitAyarlari`nda; vatandaş ucu yok → 5 dk.
  static const holdMinutes = 5;

  /// TODO(varsayım): yüzme beyanı anahtarı kriter parametresindeki beceri adı (`YUZME_BILEN`).
  static const swimDeclarationKey = 'YUZME_BILEN';

  /// `TemelDegerlendiriciler` beyan anahtarları; değer `"true"`.
  static const healthDeclarationKey = 'SAGLIK_BEYANI';
  static const parentConsentKey = 'VELI_IZNI';

  @override
  Future<ApiResult<Cart>> cart() async {
    final r = await _live.get(LiveEndpoints.cart, parse: Json.map, onHeaders: _readClock);
    return switch (r) {
      Failure(error: NotFoundException()) => const Success(Cart()),
      Failure(:final error) => Failure(error),
      Success(:final data) => Success(
        CartMappers.cart(
          data,
          expiresAt: _lastExpiryOwner == _currentUserId() ? _lastExpiry : null,
          holdMinutes: holdMinutes,
          now: _serverNow(),
        ),
      ),
    };
  }

  /// `POST rezervasyon` (`SepeteEkleCommand`). Boş sözlükler gönderilmez (web ile aynı).
  /// SEANS modelinde seçilen takvim seansı `seansId` olarak gider (sunucu ister); diğer modellerde seçim `grupId` ile.
  /// Sayaç sunucu saatiyle kurulur (yanıtın `Date` başlığı, `sunucuZamani` gelirse o): cihaz saati yanlışsa da kaymaz.
  @override
  Future<ApiResult<CartHold>> hold(ApplicationSubmission s) async {
    final r = await _live.post(
      LiveEndpoints.cart,
      body: await holdBody(s),
      parse: (d) => CartMappers.hold(Json.map(d), now: _serverNow()),
      onHeaders: _readClock,
    );
    if (r case Success(:final data)) {
      _lastExpiry = data.expiresAt;
      _lastExpiryOwner = _currentUserId();
    }
    return r;
  }

  /// `Date` saniyeye kesilir: +1 sn, kesinti yüzünden sunucu saati geride tahmin edilip yerel bitiş sunucununkini
  /// geçmesin diye. Başlık yoksa ya da okunamazsa önceki fark kalır.
  void _readClock(Headers headers) {
    if (_httpDate(headers[HttpHeaders.dateHeader]?.firstOrNull) case final date?) {
      _clockOffset = date.add(const Duration(seconds: 1)).difference(_now());
    }
  }

  static DateTime? _httpDate(String? v) {
    if (v == null) return null;
    try {
      return HttpDate.parse(v);
    } on Object {
      return null; // bozuk başlık sepet yanıtını düşürmesin
    }
  }

  DateTime _serverNow() => _now().add(_clockOffset ?? Duration.zero);

  Future<Map<String, dynamic>> holdBody(ApplicationSubmission s) async => buildHoldBody(s, selfId: await _resolveSelfId());

  /// `SepeteEkleCommand` gövdesi (etkinlik başvurusu da kullanır). [selfId] dışındaki katılımcı `cocukId` olur.
  /// Beyanlar katılım şartlarından ([ApplicationSubmission.declarations]); şartlar alınamadıysa sabit kutulardan.
  static Map<String, dynamic> buildHoldBody(ApplicationSubmission s, {required String? selfId}) {
    final beyanlar = {
      if (s.health) healthDeclarationKey: 'true',
      if (s.parentConsent) parentConsentKey: 'true',
      if (s.swimConfirmed) swimDeclarationKey: 'true',
      for (final code in s.declarations) code: 'true',
    };
    return {
      'programId': s.programId,
      if (s.participantId != selfId && s.participantId.isNotEmpty) 'cocukId': s.participantId,
      'grupId': ?s.groupId,
      if (s.sessionSale) 'seansId': ?s.sessionId,
      if (beyanlar.isNotEmpty) 'beyanlar': beyanlar,
      if (s.answers.isNotEmpty) 'basvuruYanitlari': s.answers,
      if (s.consents.isNotEmpty) 'onayKabulleri': s.consents,
      if (s.documents.isNotEmpty) 'istenenBelgeler': s.documents,
    };
  }

  /// `GET rezervasyon/on-denetim?programId&cocukId&grupId&seansId` ([sessionId] yalnız SEANS modelinde verilir).
  @override
  Future<ApiResult<Precheck>> precheck({
    required String programId,
    required String participantId,
    String? groupId,
    String? sessionId,
  }) async {
    final self = await _resolveSelfId();
    return _live.get(
      LiveEndpoints.cartPrecheck,
      query: {
        'programId': programId,
        if (participantId != self && participantId.isNotEmpty) 'cocukId': participantId,
        'grupId': ?groupId,
        'seansId': ?sessionId,
      },
      parse: (d) => ProgramApplicationMappers.precheck(Json.map(d)),
    );
  }

  /// `GET rezervasyon/istenen-belgeler?programId&cocukId` → `IstenenBelgeDto[]` (site başvuru sayfasıyla aynı). Aynı
  /// tanımdan süresi geçmemiş uygun kararı olanda `oncekiKararGecerli` (yeniden yüklenmez).
  @override
  Future<ApiResult<List<RequiredDocument>>> requiredDocuments(String programId, {String? childId}) => _live.get(
    LiveEndpoints.requiredDocuments,
    query: {'programId': programId, 'cocukId': ?childId},
    parse: (d) => Json.list(d, ApplicationDetailMappers.required),
  );

  /// Dosya `KAYIT` belgesi olarak yüklenir (çocuk adına başvuruda sahibi çocuk); sunucu sepete eklemede sahipliği,
  /// türü ve durumu doğrular (`kayit.belge_eksik`, `kayit.belge_gecersiz`).
  @override
  Future<ApiResult<String>> uploadRegistrationDocument({required String path, required String name, String? childId}) =>
      _uploader.upload(path: path, fileName: name, entityType: 'KAYIT', childId: childId);

  @override
  Future<ApiResult<void>> removeItem(String id) => _live.delete(LiveEndpoints.cartItem(id), parse: Json.ignore);

  /// Sunucuda toplu boşaltma ucu yok (`RezervasyonController` yalnız `DELETE kalem/{id}`): kalemler tek tek silinir.
  @override
  Future<ApiResult<void>> clear() => _clearItemByItem(_lastExpiry);

  /// Veli eşliğinde velinin ya da son çocuğun kalemi silinince sunucu grubun kalanını da siler: sonraki kalemin
  /// 404'ü "zaten bırakıldı" demektir, boşaltma sürer.
  Future<ApiResult<void>> _clearItemByItem(DateTime? expiry) async {
    final c = await cart();
    if (c case Failure(:final error)) return Failure(error);
    for (final item in c.dataOrNull?.items ?? const <CartItem>[]) {
      final r = await removeItem(item.id);
      if (r case Failure(:final error) when error is! NotFoundException) return Failure(error);
    }
    _forgetExpiry(expiry);
    return const Success(null);
  }

  /// Boşaltma sürerken yeni yer tutulduysa ([hold] yeni değer yazar) onun bitişi silinmez.
  void _forgetExpiry(DateTime? seen) {
    if (identical(_lastExpiry, seen)) _lastExpiry = null;
  }

  @override
  Future<ApiResult<List<EligibleDiscount>>> discounts() =>
      _live.get(LiveEndpoints.myDiscounts, parse: (d) => Json.list(d, CartMappers.discount));

  /// Bakiye kurum bazlıdır (karar 0007): sepette tek program varsa `bakiyem?programId=` ile o programın kurumu + genel
  /// bakiye (`kullanilabilir`) "Bakiyemi kullan" tutarı olur; yoksa bütün hesapların toplamı.
  @override
  Future<ApiResult<CouponWallet>> coupons() async {
    final cart = await _live.get(LiveEndpoints.cart, parse: Json.map);
    final programs = {
      for (final k in LiveJson.maps(cart.dataOrNull?['kalemler']))
        if (LiveJson.str(k, 'programId') case final id when id.isNotEmpty) id,
    };
    final results = await Future.wait([
      _live.get(LiveEndpoints.balance, query: {if (programs.length == 1) 'programId': programs.single}, parse: Json.map),
      _live.get(LiveEndpoints.coupons, parse: (d) => LiveJson.maps(d is Map ? d['kayitlar'] : d)),
    ]);
    if (results[0] case Failure(:final error)) return Failure(error);
    return Success(
      CartMappers.wallet(
        bakiye: results[0].dataOrNull as Map<String, dynamic>?,
        kuponlar: (results[1].dataOrNull as List<Map<String, dynamic>>?) ?? const [],
      ),
    );
  }

  /// `POST kupon/dogrula {kod, tutar, programId, cocukId}` → `KuponDogrulamaSonucu {gecerli, indirimTutari, mesaj}`.
  /// Önizlemedir, kupon harcanmaz. [programId] verilince sunucu kategori/kurum kapsamını programdan çözer ve tutarı
  /// katılımcının ([childId]; yoksa kendisi) indirim haklarından sonraki fiyata indirir (site de ikisini gönderir).
  @override
  Future<ApiResult<CouponCheck>> verifyCoupon(String code, {required num amount, String? programId, String? childId}) => _live.post(
    LiveEndpoints.couponVerify,
    body: {'kod': code.trim(), 'tutar': amount, 'programId': ?programId, 'cocukId': ?childId},
    parse: (d) {
      final j = Json.map(d);
      final message = '${j['mesaj'] ?? ''}'.trim();
      return CouponCheck(
        valid: j['gecerli'] == true,
        discount: (j['indirimTutari'] as num?) ?? 0,
        message: message.isEmpty ? null : message,
      );
    },
  );

  /// `POST rezervasyon/onayla` (Idempotency-Key) → ödeme bekleyen kayıt kart adımına hazırlanır
  /// ([prepareLivePayment]: ücretsize düştüyse kartsız onaylanır, değilse kart ekranı açılır).
  /// [discountId] canlıda gönderilmez: onaylı indirim hakkı sunucuda otomatik uygulanır.
  /// [useCoupon] → `bakiyeKullan` (cüzdan bakiyesi). [joinWaitlist] → `beklemeyeDus` (yalnız kullanıcı onayıyla).
  /// [couponCode] → `kuponKodu`: sunucu önce kuponu (tam fiyata, tek kaleme), sonra bakiyeyi uygular; geçersiz kupon
  /// kaydı engellemez, uyarısı kalem `mesaj`ında döner.
  @override
  Future<ApiResult<CheckoutResult>> checkout({
    required String? discountId,
    required bool useCoupon,
    required String idempotencyKey,
    bool joinWaitlist = false,
    String? couponCode,
  }) async {
    final confirm = await _live.post(
      LiveEndpoints.cartConfirm,
      body: {'beklemeyeDus': joinWaitlist, 'bakiyeKullan': useCoupon, 'kuponKodu': ?couponCode},
      headers: {'Idempotency-Key': idempotencyKey},
      parse: Json.map,
    );
    if (confirm case Failure(:final error)) return Failure(error);
    final checkout = confirm.dataOrNull!;
    _lastExpiry = null;
    if (CartMappers.failure(checkout) case final f?) {
      return Failure(ConflictException(serverMessage: f.message.isEmpty ? null : f.message, code: f.code));
    }
    final pending = CartMappers.paymentPendingIds(checkout);
    if (pending.isEmpty) return Success(CartMappers.checkoutWithoutPayment(checkout));
    return _preparePayments(pending);
  }

  /// Ödeme bekleyen her kayıt kart adımına hazırlanır ([prepareLivePayment]; ücretsize düşen kartsız onaylanır). Kart
  /// isteyenlerin ilki [CheckoutResult.orderId], kalanı [CheckoutResult.moreOrderIds]: veli eşliğinde velinin kaydı
  /// da ödenmezse süre dolunca sunucu ikisini birlikte iptal eder, ödenmiş olanı da.
  /// Onay geçtiği için hazırlık hatası da onaylı sonuçtur ([CheckoutStatus.failed]): kayıt oluştu, ödemesi
  /// Başvurularım'da; `Failure` dönseydi ekran yeri hâlâ ayrılmış sanırdı. Hatanın başlığı taşınmaz (500/404'te genel
  /// metin; açıklamayı ekran verir). Ödenmemiş öteki kayıtlar bu sonuçta da [CheckoutResult.moreOrderIds]'te.
  Future<ApiResult<CheckoutResult>> _preparePayments(List<String> ids) async {
    final card = <CheckoutResult>[];
    // [i]'de kalınca: karta hazırlanmış öncekiler ve hiç hazırlanmamış sonrakiler hâlâ ödeme bekler.
    List<String> rest(int i) => [for (final c in card) c.orderId, ...ids.skip(i + 1)];
    for (var i = 0; i < ids.length; i++) {
      switch (await prepareLivePayment(_live, ids[i])) {
        case Failure():
          return Success(CheckoutResult(orderId: ids[i], status: CheckoutStatus.failed, moreOrderIds: rest(i)));
        case Success(:final data) when data.status == CheckoutStatus.pending3ds:
          card.add(data);
        case Success(:final data) when data.status != CheckoutStatus.paid:
          return Success(data.copyWith(moreOrderIds: rest(i)));
        case Success():
      }
    }
    if (card.isEmpty) return Success(CheckoutResult(orderId: ids.first, status: CheckoutStatus.paid));
    return Success(card.first.copyWith(moreOrderIds: [for (final c in card.skip(1)) c.orderId]));
  }

  /// Kendi kaydı mı, çocuk kaydı mı: oturumdaki kişinin kimliği; oturumda yoksa profilden okunur. Önbelleğe alınmaz:
  /// hesap değişince eski kimlik kalsaydı kişinin kendi kaydı `cocukId` ile çocuk kaydı olarak giderdi.
  Future<String?> _resolveSelfId() async {
    final id = _currentUserId();
    if (id != null && id.isNotEmpty) return id;
    final me = await _live.get(LiveEndpoints.profile, parse: Json.map);
    return me.dataOrNull?['id'] as String?;
  }

  @override
  Future<ApiResult<SubmittedApplication?>> itemApplication(String itemId) =>
      _live.get(LiveEndpoints.cartItemApplication(itemId), parse: (d) => RegistrationMappers.submitted(Json.map(d)));

  @override
  Future<ApiResult<List<AcceptedConsent>>> itemConsents(String itemId) =>
      _live.get(LiveEndpoints.cartItemConsents(itemId), parse: (d) => Json.list(d, ApplicationDetailMappers.consent));
}
