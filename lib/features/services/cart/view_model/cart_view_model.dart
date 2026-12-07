import 'dart:math' as math;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/cart.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';

enum HoldPhase { none, active, low, expired }

/// Sepet ekranının tüm verisi (sepet + indirimler + kupon bakiyesi).
class CartData {
  const CartData({required this.snapshot, this.discounts = const [], this.wallet = const CouponWallet()});

  final CartSnapshot snapshot;
  final List<EligibleDiscount> discounts;
  final CouponWallet wallet;

  Cart get cart => snapshot.cart;

  CartData withSnapshot(CartSnapshot s) => CartData(snapshot: s, discounts: discounts, wallet: wallet);
}

class CheckoutOutcome {
  const CheckoutOutcome(this.kind, {this.error, this.message, this.confirmed = false});

  final PaymentOutcome kind;
  final AppException? error;

  /// Ödeme ekranının gerekçesi (banka reddi, süre doldu …).
  final String? message;

  /// Kayıt sunucuda oluştu (onay geçti): sonuç ne olursa olsun sepet boşalmıştır, kayıt Başvurularım'dadır.
  final bool confirmed;
}

/// H3 · Sepet: 5 dk rezerv sayacı (sunucu saatine göre), indirim/kupon, toplamlar, ödeme.
class CartViewModel extends LoadableViewModel<CartData> {
  CartViewModel(
    this._repo, {
    required PaymentLauncher payment,
    Clock? now,
    this.lowThreshold = const Duration(seconds: 60),
    this.autoDiscounts = false,
  }) : _payment = payment,
       _now = now ?? DateTime.now;

  final CartRepository _repo;
  final PaymentLauncher _payment;
  final Clock _now;
  final Duration lowThreshold;

  /// Canlı sistem: onaylı indirim hakkı ödeme başlatılırken sunucuda otomatik uygulanır (web ile aynı). İndirim
  /// seçtirilmez, yerelde düşülmez (yanlış tutar gösterilmesin); hak sahibine yalnız bilgi notu çıkar.
  final bool autoDiscounts;

  String? _discountId;
  bool _discountTouched = false;
  bool _useCoupon = false;
  bool _couponTouched = false;
  bool _expired = false;
  bool _paying = false;
  String? _idempotencyKey;

  /// Önizlemesi geçerli kupon kodu ve indirimi (onaylamada `kuponKodu` olarak gider).
  String? _couponCode;
  num _couponCodeDiscount = 0;
  bool _checkingCoupon = false;

  Cart? get cart => state.dataOrNull?.cart;
  List<EligibleDiscount> get discounts => state.dataOrNull?.discounts ?? const [];
  CouponWallet get wallet => state.dataOrNull?.wallet ?? const CouponWallet();
  DateTime? get deadline => state.dataOrNull?.snapshot.deadline;
  bool get expired => _expired;
  bool get paying => _paying;
  String? get discountId => _discountId;
  bool get useCoupon => _useCoupon;
  String? get couponCode => _couponCode;
  bool get checkingCoupon => _checkingCoupon;
  DateTime now() => _now();

  @override
  Future<ApiResult<CartData>> fetch() async {
    final results = await Future.wait<Object>([_repo.cart(), _repo.discounts(), _repo.coupons()]);
    final cart = results[0] as ApiResult<CartSnapshot>;
    final discounts = (results[1] as ApiResult<List<EligibleDiscount>>).dataOrNull ?? const <EligibleDiscount>[];
    final wallet = (results[2] as ApiResult<CouponWallet>).dataOrNull ?? const CouponWallet();
    return cart.map((s) => CartData(snapshot: s, discounts: discounts, wallet: wallet));
  }

  @override
  bool isEmpty(CartData data) => data.cart.items.isEmpty && !_expired;

  @override
  Future<void> load() async {
    await super.load();
    final data = state.dataOrNull;
    if (data == null || isDisposed) return;
    if (autoDiscounts) {
      _discountId = null;
    } else if (!_discountTouched || !data.discounts.any((d) => d.id == _discountId && d.usable)) {
      _discountId = data.discounts.where((d) => d.usable).firstOrNull?.id;
    }
    if (!_couponTouched) _useCoupon = data.wallet.balance > 0;
    checkExpiry();
    notify();
  }

  // ---- Rezerv sayacı ----
  Duration get remaining {
    final d = deadline;
    if (d == null) return Duration.zero;
    final left = d.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  HoldPhase get phase {
    if (_expired) return HoldPhase.expired;
    if (deadline == null) return HoldPhase.none;
    final left = remaining;
    if (left == Duration.zero) return HoldPhase.expired;
    return left <= lowThreshold ? HoldPhase.low : HoldPhase.active;
  }

  /// Halka için 0–1 (tam süre = sunucunun bildirdiği rezerv dakikası).
  double get holdProgress {
    final total = Duration(minutes: cart?.holdMinutes ?? 5).inMilliseconds;
    return total == 0 ? 0 : (remaining.inMilliseconds / total).clamp(0.0, 1.0);
  }

  /// Sayaç tıklarında ve uygulama öne geldiğinde çağrılır; süre bittiyse sepeti boşaltır.
  void checkExpiry() {
    final d = deadline;
    if (_expired || d == null || _now().isBefore(d)) return;
    _expired = true;
    final data = state.dataOrNull;
    if (data != null) {
      state = ViewSuccess(data.withSnapshot(CartSnapshot(cart: data.cart.copyWith(items: const []), deadline: d)));
    } else {
      notify();
    }
    _repo.clear();
  }

  /// Arka plandan dönüşte sunucu süresiyle yeniden eşitle.
  Future<void> resync() async {
    if (_expired || state.dataOrNull == null) return;
    checkExpiry();
    if (_expired) return;
    final r = await _repo.cart();
    final current = state.dataOrNull;
    if (isDisposed || _expired || current == null) return;
    if (r case Success(:final data) when data.cart.items.isNotEmpty) {
      state = ViewSuccess(current.withSnapshot(data));
    }
    checkExpiry();
  }

  // ---- İndirim / kupon ----
  void selectDiscount(String? id) {
    if (autoDiscounts) return;
    if (id != null && !discounts.any((d) => d.id == id && d.usable)) return;
    _discountTouched = true;
    _discountId = id;
    notify();
  }

  void setUseCoupon({required bool value}) {
    _couponTouched = true;
    _useCoupon = value && wallet.balance > 0;
    notify();
  }

  /// Kupon kodunu önizler (`kupon/dogrula`; kupon harcanmaz). Geçerliyse kod onaylamada gönderilir ve indirim
  /// toplamda görünür. Geçersizse sunucunun sebebi döner (yoksa boş metin → ekranda genel uyarı).
  Future<String?> applyCouponCode(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty || _checkingCoupon) return null;
    _checkingCoupon = true;
    notify();
    final r = await _repo.verifyCoupon(trimmed, amount: subtotal);
    _checkingCoupon = false;
    if (isDisposed) return null;
    String? problem;
    switch (r) {
      case Success(data: CouponCheck(valid: true, :final discount)):
        _couponCode = trimmed;
        _couponCodeDiscount = discount;
        _idempotencyKey = null; // farklı gövdeyle aynı anahtar sunucuda `idempotency.farkli_istek` verir
      case Success(data: CouponCheck(:final message)):
        problem = message ?? '';
      case Failure(:final error):
        problem = error.serverMessage ?? '';
    }
    notify();
    return problem;
  }

  void removeCouponCode() {
    if (_couponCode == null) return;
    _couponCode = null;
    _couponCodeDiscount = 0;
    _idempotencyKey = null;
    notify();
  }

  num get subtotal => cart?.subtotal ?? 0;

  int get discountRate => autoDiscounts ? 0 : discounts.where((d) => d.id == _discountId).firstOrNull?.rate ?? 0;

  /// [autoDiscounts] açıkken ödemede uygulanabilecek hakların adları (bilgi notu); hak yoksa null.
  String? get autoDiscountNames {
    if (!autoDiscounts) return null;
    final names = [for (final d in discounts) if (d.usable && d.name.isNotEmpty) d.name];
    return names.isEmpty ? null : names.join(', ');
  }

  num get discountAmount => _round(subtotal * discountRate / 100);

  /// Kupon kodu indirimi: önizlemedeki tutar, ödenecekten fazla olamaz (sunucu da tam fiyatı aşmaz).
  num get couponCodeAmount => _couponCode == null ? 0 : _round(math.max(0, math.min(_couponCodeDiscount, subtotal - discountAmount)));

  /// Bakiye kupondan sonra kalan tutarı karşılar (sunucudaki sıra).
  num get couponAmount =>
      _useCoupon ? _round(math.max(0, math.min(wallet.balance, subtotal - discountAmount - couponCodeAmount))) : 0;

  num get total => _round(math.max(0, subtotal - discountAmount - couponCodeAmount - couponAmount));

  static num _round(num v) => (v * 100).round() / 100;

  // ---- Bekleme listesi (yer tutulamayan kalem) ----
  bool get hasWaitlist => cart?.items.any((i) => i.waitlist) ?? false;

  /// Sepetteki her kalem bekleme listesine gidecek: ödeme yok, sayaç yok.
  bool get allWaitlist => (cart?.items.isNotEmpty ?? false) && cart!.items.every((i) => i.waitlist);

  /// Bekleme listesine yazılma onayı eksik: kullanıcı onaylayana kadar onay düğmesi kapalı.
  bool get needsWaitlistConsent => cart?.items.any((i) => i.waitlist && !i.waitlistConsent) ?? false;

  bool get waitlistConsent => !needsWaitlistConsent && hasWaitlist;

  void setWaitlistConsent({required bool value}) {
    final data = state.dataOrNull;
    if (data == null) return;
    for (final i in data.cart.items.where((i) => i.waitlist)) {
      _repo.setWaitlistConsent(i.id, value: value);
    }
    final items = [for (final i in data.cart.items) i.waitlist ? i.copyWith(waitlistConsent: value) : i];
    state = ViewSuccess(data.withSnapshot(CartSnapshot(cart: data.cart.copyWith(items: items), deadline: data.snapshot.deadline)));
  }

  bool get canPay => !_expired && !_paying && (cart?.items.isNotEmpty ?? false) && !needsWaitlistConsent;

  // ---- Ödeme ----
  Future<CheckoutOutcome> checkout() async {
    if (!canPay) return const CheckoutOutcome(PaymentOutcome.failed);
    _paying = true;
    notify();
    final key = _idempotencyKey ??= 'chk-${_now().microsecondsSinceEpoch}';
    final r = await _repo.checkout(discountId: _discountId, useCoupon: _useCoupon, idempotencyKey: key, couponCode: _couponCode);
    if (isDisposed) return const CheckoutOutcome(PaymentOutcome.failed);
    final outcome = switch (r) {
      Failure(:final error) => CheckoutOutcome(PaymentOutcome.failed, error: error),
      Success(:final data) when data.status == CheckoutStatus.paid => const CheckoutOutcome(PaymentOutcome.success, confirmed: true),
      Success(:final data) when data.status == CheckoutStatus.pending3ds => await _pay(data),
      Success(:final data) => CheckoutOutcome(PaymentOutcome.failed, message: data.message, confirmed: true),
    };
    if (isDisposed) return outcome;
    if (outcome.kind != PaymentOutcome.failed || outcome.confirmed) _idempotencyKey = null;
    _paying = false;
    notify();
    return outcome;
  }

  /// Onay geçti, kart gerekli: ödeme ekranı (tutar sunucudan; mock'ta sepet toplamı).
  Future<CheckoutOutcome> _pay(CheckoutResult data) async {
    final items = cart?.items ?? const [];
    final r = await _payment.pay(
      PaymentRequest(registrationId: data.orderId, amount: data.amount ?? total, title: items.length == 1 ? items.single.title : null),
    );
    return CheckoutOutcome(r.outcome, message: r.message, confirmed: true);
  }
}
