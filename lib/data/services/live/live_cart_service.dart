import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/benefits.dart';
import '../../models/services/cart.dart';
import '../../models/services/program_application.dart';
import '../cart_service.dart';
import 'live_payment_launcher.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı "rezervasyon" (iç adı sepet): yer tut → onayla → ödeme başlat.
/// Mobil `itemId` = program GUID, `participantId` = vatandaş (kendisi) ya da çocuk GUID.
class LiveCartService extends CartService {
  LiveCartService(super.live, {required LivePaymentTracker tracker, DateTime Function()? now})
    : _live = live,
      _tracker = tracker,
      _now = now ?? DateTime.now;

  final DioClient _live;
  final LivePaymentTracker _tracker;
  final DateTime Function() _now;

  /// `SepetDto.rezervasyonBitis` yoksa (eski sunucu) son yer tutma yanıtındaki bitiş kullanılır.
  DateTime? _lastExpiry;
  String? _selfId;

  /// TODO(varsayım): rezervasyon süresi `KayitAyarlari`nda; vatandaş ucu yok → 5 dk.
  static const holdMinutes = 5;

  /// TODO(varsayım): yüzme beyanı anahtarı kriter parametresindeki beceri adı (`YUZME_BILEN`).
  static const swimDeclarationKey = 'YUZME_BILEN';

  /// `TemelDegerlendiriciler` beyan anahtarları; değer `"true"`.
  static const healthDeclarationKey = 'SAGLIK_BEYANI';
  static const parentConsentKey = 'VELI_IZNI';

  @override
  Future<ApiResult<Cart>> cart() async {
    final r = await _live.get(LiveEndpoints.cart, parse: Json.map);
    return switch (r) {
      Failure(error: NotFoundException()) => const Success(Cart()),
      Failure(:final error) => Failure(error),
      Success(:final data) => Success(CartMappers.cart(data, expiresAt: _lastExpiry, holdMinutes: holdMinutes)),
    };
  }

  /// `POST rezervasyon` (`SepeteEkleCommand`). Boş sözlükler gönderilmez (web ile aynı).
  /// TODO(varsayım): takvim seans kimliği yer tutma gövdesinde yok; seçim `grupId` ile yapılır, `sessionId` gönderilmez.
  @override
  Future<ApiResult<CartHold>> hold(ApplicationSubmission s) async {
    final r = await _live.post(LiveEndpoints.cart, body: await holdBody(s), parse: (d) => CartMappers.hold(Json.map(d), now: _now()));
    if (r case Success(:final data)) _lastExpiry = data.expiresAt;
    return r;
  }

  Future<Map<String, dynamic>> holdBody(ApplicationSubmission s) async => buildHoldBody(s, selfId: await _resolveSelfId());

  /// `SepeteEkleCommand` gövdesi (etkinlik başvurusu da kullanır). [selfId] dışındaki katılımcı `cocukId` olur.
  static Map<String, dynamic> buildHoldBody(ApplicationSubmission s, {required String? selfId}) {
    final beyanlar = {
      if (s.health) healthDeclarationKey: 'true',
      if (s.parentConsent) parentConsentKey: 'true',
      if (s.swimConfirmed) swimDeclarationKey: 'true',
    };
    return {
      'programId': s.programId,
      if (s.participantId != selfId && s.participantId.isNotEmpty) 'cocukId': s.participantId,
      'grupId': ?s.groupId,
      if (beyanlar.isNotEmpty) 'beyanlar': beyanlar,
      if (s.answers.isNotEmpty) 'basvuruYanitlari': s.answers,
      if (s.consents.isNotEmpty) 'onayKabulleri': s.consents,
    };
  }

  /// `GET rezervasyon/on-denetim?programId&cocukId&grupId`.
  @override
  Future<ApiResult<Precheck>> precheck({required String programId, required String participantId, String? groupId}) async {
    final self = await _resolveSelfId();
    return _live.get(
      LiveEndpoints.cartPrecheck,
      query: {'programId': programId, if (participantId != self && participantId.isNotEmpty) 'cocukId': participantId, 'grupId': ?groupId},
      parse: (d) => ProgramApplicationMappers.precheck(Json.map(d)),
    );
  }

  @override
  Future<ApiResult<void>> removeItem(String id) => _live.delete(LiveEndpoints.cartItem(id), parse: Json.ignore);

  /// `DELETE rezervasyon` (204). Uç yayında değilse (404 / 405) kalemler tek tek silinir.
  @override
  Future<ApiResult<void>> clear() async {
    final r = await _live.delete(LiveEndpoints.cart, parse: Json.ignore);
    if (!_endpointMissing(r)) {
      if (r is Success) _lastExpiry = null;
      return r;
    }
    return _clearItemByItem();
  }

  static bool _endpointMissing(ApiResult<void> r) => switch (r) {
    Failure(error: NotFoundException()) => true,
    Failure(error: ServerException(statusCode: 405)) => true,
    _ => false,
  };

  Future<ApiResult<void>> _clearItemByItem() async {
    final c = await cart();
    if (c case Failure(:final error)) return Failure(error);
    for (final item in c.dataOrNull?.items ?? const <CartItem>[]) {
      final r = await removeItem(item.id);
      if (r case Failure(:final error)) return Failure(error);
    }
    _lastExpiry = null;
    return const Success(null);
  }

  @override
  Future<ApiResult<List<EligibleDiscount>>> discounts() =>
      _live.get(LiveEndpoints.myDiscounts, parse: (d) => Json.list(d, CartMappers.discount));

  @override
  Future<ApiResult<CouponWallet>> coupons() async {
    final results = await Future.wait([
      _live.get(LiveEndpoints.balance, parse: Json.map),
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

  /// `POST rezervasyon/onayla` (Idempotency-Key) → ödeme bekleyen kayıt için `POST odeme/baslat`.
  /// [discountId] canlıda gönderilmez: onaylı indirim hakkı sunucuda otomatik uygulanır.
  /// [useCoupon] → `bakiyeKullan` (cüzdan bakiyesi). [joinWaitlist] → `beklemeyeDus` (yalnız kullanıcı onayıyla).
  @override
  Future<ApiResult<CheckoutResult>> checkout({
    required String? discountId,
    required bool useCoupon,
    required String idempotencyKey,
    bool joinWaitlist = false,
  }) async {
    final confirm = await _live.post(
      LiveEndpoints.cartConfirm,
      body: {'beklemeyeDus': joinWaitlist, 'bakiyeKullan': useCoupon},
      headers: {'Idempotency-Key': idempotencyKey},
      parse: Json.map,
    );
    if (confirm case Failure(:final error)) return Failure(error);
    final checkout = confirm.dataOrNull!;
    _lastExpiry = null;
    if (CartMappers.failure(checkout) case final f?) {
      return Failure(ConflictException(serverMessage: f.message.isEmpty ? null : f.message, code: f.code));
    }
    final pending = CartMappers.paymentPendingItem(checkout);
    if (pending == null) return Success(CartMappers.checkoutWithoutPayment(checkout));

    return startLivePayment(_live, _tracker, pending['kayitId'] as String);
  }

  Future<String?> _resolveSelfId() async {
    if (_selfId != null) return _selfId;
    final me = await _live.get(LiveEndpoints.profile, parse: Json.map);
    return _selfId = me.dataOrNull?['id'] as String?;
  }
}
