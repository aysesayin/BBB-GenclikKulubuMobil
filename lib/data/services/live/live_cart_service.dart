import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/benefits.dart';
import '../../models/services/cart.dart';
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

  @override
  Future<ApiResult<Cart>> cart() async {
    final r = await _live.get(LiveEndpoints.cart, parse: Json.map);
    return switch (r) {
      Failure(error: NotFoundException()) => const Success(Cart()),
      Failure(:final error) => Failure(error),
      Success(:final data) => Success(CartMappers.cart(data, expiresAt: _lastExpiry, holdMinutes: holdMinutes)),
    };
  }

  @override
  Future<ApiResult<CartHold>> hold({
    required String itemId,
    required String sessionId,
    required String participantId,
    required bool swimConfirmed,
  }) async {
    final self = await _resolveSelfId();
    // TODO(varsayım): takvim seans kimliği (`Seans`) yer tutma gövdesinde yok; grup seçimi `grupId` ile yapılır.
    // Seans = program varsayılır, `sessionId` gönderilmez.
    final r = await _live.post(
      LiveEndpoints.cart,
      body: {
        'programId': itemId,
        if (participantId != self && participantId.isNotEmpty) 'cocukId': participantId,
        if (swimConfirmed) 'beyanlar': {swimDeclarationKey: 'true'},
      },
      parse: (d) => CartMappers.hold(Json.map(d), now: _now(), holdMinutes: holdMinutes),
    );
    if (r case Success(:final data)) _lastExpiry = data.expiresAt;
    return r;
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
  /// [useCoupon] → `bakiyeKullan` (cüzdan bakiyesi).
  @override
  Future<ApiResult<CheckoutResult>> checkout({required String? discountId, required bool useCoupon, required String idempotencyKey}) async {
    final confirm = await _live.post(
      LiveEndpoints.cartConfirm,
      body: {'beklemeyeDus': true, 'bakiyeKullan': useCoupon},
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

    final kayitId = pending['kayitId'] as String;
    final payment = await _live.post(
      LiveEndpoints.paymentStart,
      body: {'kayitId': kayitId, 'redirectUri': _paymentReturnUrl},
      parse: (d) => CartMappers.checkout(Json.map(d), fallbackOrderId: kayitId),
    );
    if (payment case Success(:final data) when data.status == CheckoutStatus.pending3ds) {
      _tracker.pendingPaymentId = data.orderId;
    }
    return payment;
  }

  static String get _paymentReturnUrl => ApiConfig.paymentReturnUrl;

  Future<String?> _resolveSelfId() async {
    if (_selfId != null) return _selfId;
    final me = await _live.get(LiveEndpoints.profile, parse: Json.map);
    return _selfId = me.dataOrNull?['id'] as String?;
  }
}
