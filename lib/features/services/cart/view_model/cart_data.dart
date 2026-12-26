import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/cart.dart';
import '../../../../data/services/cart_payment_launcher.dart';

/// Satın alma ekranının tüm verisi (ayrılan kayıt + indirimler + bakiye).
class CartData {
  const CartData({required this.snapshot, this.discounts = const [], this.wallet = const CouponWallet()});

  final CartSnapshot snapshot;
  final List<EligibleDiscount> discounts;
  final CouponWallet wallet;

  Cart get cart => snapshot.cart;

  CartData withSnapshot(CartSnapshot s) => CartData(snapshot: s, discounts: discounts, wallet: wallet);
}

extension CartCouponItem on Cart {
  /// Kupon kodunun uygulandığı kalem: veli eşliğinde sunucu kodu onayda yalnız velinin kalemine verir (veli
  /// ücretsizse kod düşer); eşlik yoksa bekleme listesinde olmayan ilk kalem, o da yoksa ilk kalem.
  CartItem? get couponItem =>
      items.where((i) => i.escort == Escort.parent).firstOrNull ??
      items.where((i) => !i.waitlist).firstOrNull ??
      items.firstOrNull;
}

/// Kupon kodu önizlemesinin geçmeme sebebi. Kupon geçersizse [invalid] (sunucunun sebebi [message]; yoksa ekran kupon
/// uyarısını gösterir); istek başka bir hatayla düştüyse (çocuk profili 403, ağ, bakım …) [error]: ekran onu ortak
/// hata metniyle yerelleştirir, "kupon geçersiz" demez.
class CouponProblem {
  const CouponProblem.invalid([this.message]) : error = null;
  const CouponProblem.error(AppException this.error) : message = null;

  /// Geçersiz kupon için sunucunun sebebi; boşsa null.
  final String? message;

  /// Kupondan bağımsız istek hatası; geçersiz kuponda null.
  final AppException? error;

  bool get isInvalidCoupon => error == null;
}

class CheckoutOutcome {
  const CheckoutOutcome(
    this.kind, {
    this.error,
    this.message,
    this.confirmed = false,
    this.unpaidLeft = false,
    this.notStarted = false,
    this.documentReview = false,
    this.paymentAfterReview = false,
  });

  /// Onay geçti, ödenecek kayıt kalmadı; belge incelemesi sunucunun yanıtından ([CheckoutResult.documentReview]).
  CheckoutOutcome.done(CheckoutResult r)
    : this(
        PaymentOutcome.success,
        confirmed: true,
        documentReview: r.documentReview,
        paymentAfterReview: r.paymentAfterReview,
      );

  /// Onay geçti, ödeme başlatılamadı (sunucu sonucu `failed`); öteki kayıt da ödeme bekliyorsa [unpaidLeft].
  CheckoutOutcome.paymentNotStarted(CheckoutResult r)
    : this(
        PaymentOutcome.failed,
        message: r.message,
        confirmed: true,
        notStarted: true,
        unpaidLeft: r.moreOrderIds.isNotEmpty,
      );

  final PaymentOutcome kind;
  final AppException? error;

  /// Gerekçe: ödeme ekranından (banka reddi, süre doldu …) ya da ödeme başlatılamadıysa sunucudan.
  final String? message;

  /// Kayıt sunucuda oluştu (onay geçti): sonuç ne olursa olsun ayrılan yer kayda dönmüştür, kayıt Başvurularım'dadır.
  final bool confirmed;

  /// Onayda birden çok kayıt ödeme bekliyordu (veli eşliği) ve hepsi ödenmedi: kalanı süre dolmadan
  /// Başvurularım'dan ödenmeli, yoksa sunucu kayıtların hepsini iptal eder.
  final bool unpaidLeft;

  /// Onay geçti ama ödeme başlatılamadı: kayıt Başvurularım'da ödeme bekliyor (ekranda gerekçeden önce söylenir).
  final bool notStarted;

  /// Kayıt belge incelemesine girdi: "ödemen alındı" değil, incelemenin sürdüğü yazılır. [paymentAfterReview]: ücretli,
  /// ödeme adımı belgeler uygun bulununca Başvurularım'da açılır.
  final bool documentReview, paymentAfterReview;
}
