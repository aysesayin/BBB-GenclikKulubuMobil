import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../models/services/application_details.dart';
import '../models/services/benefits.dart';
import '../models/services/cart.dart';
import '../models/services/program_application.dart';
import '../models/services/program_extras.dart';
import '../services/cart_service.dart';

typedef Clock = DateTime Function();

/// Sepet: 5 dk kontenjan rezervi, indirim/kupon, ödeme başlatma.
///
/// **Sepet aynı anda tek kayıt taşır** (web ile aynı): sunucu onayda sepetteki bütün kalemleri tek bir
/// `beklemeyeDus` değeriyle kesinleştirir ve ödeme süresi kısadır. Bu yüzden [hold] önce diğer kalemleri bırakır.
abstract interface class CartRepository {
  /// Sepeti getirir; rezerv bitişi cihaz saatine çevrilmiş olarak döner.
  Future<ApiResult<CartSnapshot>> cart();

  /// Sepetteki diğer kalemleri bırakıp [s] için yer tutar. Kontenjan doluysa kalem [CartHold.waitlist] döner.
  Future<ApiResult<CartHold>> hold(ApplicationSubmission s);

  /// Kayıt öncesi engel ve uyarılar (yer tutmaz). [sessionId] yalnız SEANS modelinde (seçilen seans).
  Future<ApiResult<Precheck>> precheck({required String programId, required String participantId, String? groupId, String? sessionId});

  /// Yer tutulamayan kalem için bekleme listesi onayı (sepet ekranındaki kutucuk).
  void setWaitlistConsent(String cartItemId, {required bool value});
  Future<ApiResult<void>> removeItem(String id);

  /// Kullanıcı ödemeye geçmeden ayrılınca. Süresi dolan yeri sunucu kendisi bırakır; bunun için çağrılmaz.
  Future<ApiResult<void>> clear();
  Future<ApiResult<List<EligibleDiscount>>> discounts();
  Future<ApiResult<CouponWallet>> coupons();

  /// Kupon kodu önizlemesi; kupon harcanmaz. [amount] = kalemin indirimden önceki fiyatı; [programId] ve [childId]
  /// (çocuk kaydında) verilince sunucu kuponun kapsamını ve katılımcının indirim haklarını onlardan çözer.
  Future<ApiResult<CouponCheck>> verifyCoupon(String code, {required num amount, String? programId, String? childId});

  /// Kayıt özetindeki indirim dökümü (`indirim/onizleme`): [amount] programın indirimsiz ücreti (₺), [childId] çocuk
  /// adına kayıtta. Önizleme alınamazsa kayıt engellenmez; kesin tutar ödeme başlatılırken sunucudan gelir.
  Future<ApiResult<DiscountPreview>> discountPreview({required String programId, required num amount, String? childId});
  Future<ApiResult<CheckoutResult>> checkout({
    required String? discountId,
    required bool useCoupon,
    required String idempotencyKey,
    String? couponCode,
  });

  /// Satın al ekranında kalemin gönderilen başvuru yanıtları ve kabul edilen onayları.
  Future<ApiResult<SubmittedApplication?>> itemApplication(String itemId);
  Future<ApiResult<List<AcceptedConsent>>> itemConsents(String itemId);

  /// Başvuru ekranı: programın istediği belgeler ve belge yükleme (`varlikTipi=KAYIT`, belge kimliği döner).
  Future<ApiResult<List<RequiredDocument>>> requiredDocuments(String programId, {String? childId});
  Future<ApiResult<String>> uploadRegistrationDocument({required String path, required String name, String? childId});
}

/// Sunucu saatine göre rezerv bitişini cihaz saatine çevirir.
///
/// `kalan = expiresAt − serverTime` yanıt anında ölçülür, `deadline = şimdi + kalan`.
/// Böylece cihaz saati yanlış olsa da sayaç sunucuyla aynı kalır; arka plandan
/// dönüldüğünde de mutlak [deadline] üzerinden hesaplandığı için kaymaz.
/// Bir rezerv yeniden senkronlanırken süre asla uzatılmaz (yalnız [reset] ile).
class HoldClock {
  HoldClock({Clock? now}) : _now = now ?? DateTime.now;

  final Clock _now;
  DateTime? _deadline;

  DateTime? get deadline => _deadline;

  DateTime? sync({required DateTime? expiresAt, DateTime? serverTime, bool reset = false}) {
    if (expiresAt == null) return _deadline = null;
    final now = _now();
    final remaining = expiresAt.difference(serverTime ?? now);
    final local = now.add(remaining.isNegative ? Duration.zero : remaining);
    final current = _deadline;
    if (!reset && current != null && current.isAfter(now) && current.isBefore(local)) return current;
    return _deadline = local;
  }

  void clear() => _deadline = null;
}

class CartRepositoryImpl implements CartRepository {
  CartRepositoryImpl(this._service, {HoldClock? clock}) : _clock = clock ?? HoldClock();

  final CartService _service;
  final HoldClock _clock;

  /// Yer tutulamayan kalemler ve bekleme listesi onayları (kalem id ile, bellekte).
  final Set<String> _waitlistItems = {};
  final Map<String, bool> _waitlistConsents = {};

  /// Belge yüklenerek tutulan kalemler (kalem id ile, bellekte): kayıt belge incelemesine girer.
  final Set<String> _documentItems = {};

  /// Son okunan sepet: onayda `beklemeyeDus` bu kalemlerden hesaplanır.
  Cart? _last;

  @override
  Future<ApiResult<CartSnapshot>> cart() async => (await _service.cart()).map((raw) {
        final c = raw.copyWith(
          items: [
            for (final i in raw.items)
              i.copyWith(
                waitlist: i.waitlist || _waitlistItems.contains(i.id),
                waitlistConsent: _waitlistConsents[i.id] ?? false,
                documentReview: _documentItems.contains(i.id),
              ),
          ],
        );
        _last = c;
        if (c.items.isEmpty || c.items.every((i) => i.waitlist)) {
          _clock.clear();
          return CartSnapshot(cart: c.copyWith(expiresAt: null), deadline: null);
        }
        return CartSnapshot(cart: c, deadline: _clock.sync(expiresAt: c.expiresAt, serverTime: c.serverTime));
      });

  @override
  Future<ApiResult<CartHold>> hold(ApplicationSubmission s) async {
    final released = await _releaseAll();
    if (released case Failure(:final error)) return Failure(error);
    final r = await _service.hold(s);
    if (r case Success(:final data)) {
      if (s.documents.isNotEmpty) _documentItems.add(data.cartItemId);
      if (data.waitlist) {
        _waitlistItems.add(data.cartItemId);
        _waitlistConsents[data.cartItemId] = s.waitlistConsent;
        _clock.clear();
      } else {
        // TODO(varsayım): Yeni kalem eklenince sunucu rezervi yeniden 5 dk'ya kurar.
        _clock.sync(expiresAt: data.expiresAt, serverTime: data.serverTime, reset: true);
      }
    }
    return r;
  }

  /// Tek kayıt kuralı: yeni kayda başlamadan sepetteki her kalem bırakılır (kullanıcıya başvuru ekranında söylenir).
  /// Veli eşliğinde bir kalem silinince sunucu grubun kalanını da siler: sonraki kalemin 404'ü "zaten bırakıldı".
  Future<ApiResult<void>> _releaseAll() async {
    final current = await _service.cart();
    if (current case Failure(:final error)) return Failure(error);
    for (final item in current.dataOrNull?.items ?? const <CartItem>[]) {
      final r = await removeItem(item.id);
      if (r case Failure(:final error) when error is! NotFoundException) return Failure(error);
    }
    _clock.clear();
    return const Success(null);
  }

  @override
  Future<ApiResult<Precheck>> precheck({required String programId, required String participantId, String? groupId, String? sessionId}) =>
      _service.precheck(programId: programId, participantId: participantId, groupId: groupId, sessionId: sessionId);

  @override
  void setWaitlistConsent(String cartItemId, {required bool value}) => _waitlistConsents[cartItemId] = value;

  /// 404: kalem sunucuda zaten yok (eşlik grubuyla birlikte silindi); yerel bekleme kaydı da düşer.
  @override
  Future<ApiResult<void>> removeItem(String id) async {
    final r = await _service.removeItem(id);
    if (r case Success() || Failure(error: NotFoundException())) {
      _waitlistItems.remove(id);
      _waitlistConsents.remove(id);
      _documentItems.remove(id);
    }
    return r;
  }

  @override
  Future<ApiResult<void>> clear() {
    _clock.clear();
    _waitlistItems.clear();
    _waitlistConsents.clear();
    _documentItems.clear();
    return _service.clear();
  }

  @override
  Future<ApiResult<List<EligibleDiscount>>> discounts() => _service.discounts();

  @override
  Future<ApiResult<CouponWallet>> coupons() => _service.coupons();

  @override
  Future<ApiResult<CouponCheck>> verifyCoupon(String code, {required num amount, String? programId, String? childId}) =>
      _service.verifyCoupon(code, amount: amount, programId: programId, childId: childId);

  @override
  Future<ApiResult<DiscountPreview>> discountPreview({required String programId, required num amount, String? childId}) =>
      _service.discountPreview(programId: programId, amount: amount, childId: childId);

  @override
  Future<ApiResult<CheckoutResult>> checkout({
    required String? discountId,
    required bool useCoupon,
    required String idempotencyKey,
    String? couponCode,
  }) async {
    // Bekleme listesine yalnız kullanıcı açıkça onayladıysa yazılır; onaysız dolu kalem onayda düşer.
    final waiting = (_last?.items ?? const <CartItem>[]).where((i) => i.waitlist).toList();
    final joinWaitlist = waiting.isNotEmpty && waiting.every((i) => _waitlistConsents[i.id] ?? false);
    final r = await _service.checkout(
      discountId: discountId,
      useCoupon: useCoupon,
      idempotencyKey: idempotencyKey,
      joinWaitlist: joinWaitlist,
      couponCode: couponCode,
    );
    if (r is Success<CheckoutResult>) {
      _clock.clear();
      _waitlistItems.clear();
      _waitlistConsents.clear();
      _documentItems.clear();
    }
    return r;
  }

  @override
  Future<ApiResult<SubmittedApplication?>> itemApplication(String itemId) => _service.itemApplication(itemId);

  @override
  Future<ApiResult<List<AcceptedConsent>>> itemConsents(String itemId) => _service.itemConsents(itemId);

  @override
  Future<ApiResult<List<RequiredDocument>>> requiredDocuments(String programId, {String? childId}) =>
      _service.requiredDocuments(programId, childId: childId);

  @override
  Future<ApiResult<String>> uploadRegistrationDocument({required String path, required String name, String? childId}) =>
      _service.uploadRegistrationDocument(path: path, name: name, childId: childId);
}
