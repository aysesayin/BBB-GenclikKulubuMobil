import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view_model/cart_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

void main() {
  late MockCartRepository repo;
  late MockPaymentLauncher payment;
  late FakeClock clock;

  CartViewModel build() => CartViewModel(repo, payment: payment, now: clock.call);

  setUpAll(registerPaymentFallback);

  void stubCheckout(ApiResult<CheckoutResult> r) => when(
    () => repo.checkout(
      discountId: any(named: 'discountId'),
      useCoupon: any(named: 'useCoupon'),
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).thenAnswer((_) async => r);

  setUp(() {
    repo = MockCartRepository();
    payment = MockPaymentLauncher();
    clock = FakeClock(kNow);
    when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow.add(const Duration(minutes: 5)))));
    when(() => repo.discounts()).thenAnswer((_) async => const Success([kStudent, kSibling]));
    when(() => repo.coupons()).thenAnswer((_) async => const Success(kWallet));
    when(() => repo.clear()).thenAnswer((_) async => const Success<void>(null));
  });

  group('toplamlar', () {
    test('varsayılan: ilk onaylı indirim + kupon açık → 100 − 50 − 30 = 20', () async {
      final vm = build();
      await vm.load();
      expect(vm.discountId, 'dsc-ogrenci');
      expect(vm.useCoupon, isTrue);
      expect(vm.subtotal, 100);
      expect(vm.discountAmount, 50);
      expect(vm.couponAmount, 30);
      expect(vm.total, 20);
    });

    test('onaysız indirim seçilemez; "indirim kullanma" ve kupon kapatma', () async {
      final vm = build();
      await vm.load();
      vm.selectDiscount('dsc-kardes');
      expect(vm.discountId, 'dsc-ogrenci');
      vm.selectDiscount(null);
      expect(vm.total, 70);
      vm.setUseCoupon(value: false);
      expect(vm.total, 100);
    });

    test('kupon kodu: geçerliyse indirim önce koddan, bakiye kalandan; kod onaylamaya gider, kaldırılabilir', () async {
      when(() => repo.verifyCoupon(any(), amount: any(named: 'amount')))
          .thenAnswer((_) async => const Success(CouponCheck(valid: true, discount: 40)));
      final vm = build();
      await vm.load();
      expect(await vm.applyCouponCode(' genc40 '), isNull);
      verify(() => repo.verifyCoupon('genc40', amount: 100)).called(1);
      expect(vm.couponCode, 'genc40');
      expect(vm.couponCodeAmount, 40, reason: '100 − 50 indirim = 50; kod 40');
      expect(vm.couponAmount, 10, reason: 'bakiye 30, kalan 10');
      expect(vm.total, 0);

      stubCheckout(const Success(CheckoutResult(orderId: 'o', status: CheckoutStatus.paid)));
      when(
        () => repo.checkout(
          discountId: any(named: 'discountId'),
          useCoupon: any(named: 'useCoupon'),
          idempotencyKey: any(named: 'idempotencyKey'),
          couponCode: any(named: 'couponCode'),
        ),
      ).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'o', status: CheckoutStatus.paid)));
      await vm.checkout();
      verify(
        () => repo.checkout(
          discountId: any(named: 'discountId'),
          useCoupon: any(named: 'useCoupon'),
          idempotencyKey: any(named: 'idempotencyKey'),
          couponCode: 'genc40',
        ),
      ).called(1);

      vm.removeCouponCode();
      expect(vm.couponCode, isNull);
      expect(vm.total, 20);
    });

    test('kupon kodu geçersizse sunucunun sebebi döner, kod uygulanmaz', () async {
      when(() => repo.verifyCoupon(any(), amount: any(named: 'amount')))
          .thenAnswer((_) async => const Success(CouponCheck(valid: false, message: 'Kuponun geçerlilik süresi dolmuş.')));
      final vm = build();
      await vm.load();
      expect(await vm.applyCouponCode('ESKI'), 'Kuponun geçerlilik süresi dolmuş.');
      expect(vm.couponCode, isNull);
      expect(vm.total, 20);
    });

    test('kupon tutarı ödenecekten büyük olamaz', () async {
      when(() => repo.coupons()).thenAnswer((_) async => const Success(CouponWallet(balance: 80)));
      final vm = build();
      await vm.load();
      expect(vm.couponAmount, 50);
      expect(vm.total, 0);
    });

    test('canlı: indirim ödemede sunucuda uygulanır → seçtirilmez, tutardan düşülmez, onaya gönderilmez; hak adı notta', () async {
      final vm = CartViewModel(repo, payment: payment, now: clock.call, autoDiscounts: true);
      await vm.load();
      expect(vm.discountId, isNull);
      vm.selectDiscount('dsc-ogrenci');
      expect(vm.discountId, isNull);
      expect(vm.discountAmount, 0);
      expect(vm.total, 70, reason: '100 − 30 kupon; indirim banka sayfasındaki tutarda');
      expect(vm.autoDiscountNames, 'Öğrenci indirimi', reason: 'onaysız (kardeş) hak notta yer almaz');
      stubCheckout(const Success(CheckoutResult(orderId: 'o', status: CheckoutStatus.paid)));
      await vm.checkout();
      verify(() => repo.checkout(discountId: null, useCoupon: true, idempotencyKey: any(named: 'idempotencyKey'))).called(1);

      final mock = build();
      await mock.load();
      expect(mock.autoDiscountNames, isNull);
    });

    test('indirim / kupon uçları hata verirse sepet yine açılır', () async {
      when(() => repo.discounts()).thenAnswer((_) async => const Failure(NetworkException()));
      when(() => repo.coupons()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = build();
      await vm.load();
      expect(vm.state, isA<ViewSuccess<CartData>>());
      expect(vm.total, 100);
    });

    test('boş sepet → ViewEmpty', () async {
      when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow, items: const [])));
      final vm = build();
      await vm.load();
      expect(vm.state, isA<ViewEmpty<CartData>>());
    });
  });

  group('5 dk rezerv', () {
    test('faz: active → low (≤60 sn) → expired; süre dolunca sepet boşaltılır', () async {
      final vm = build();
      await vm.load();
      expect(vm.phase, HoldPhase.active);
      expect(vm.remaining, const Duration(minutes: 5));
      clock.advance(const Duration(minutes: 4, seconds: 1));
      expect(vm.phase, HoldPhase.low);
      vm.checkExpiry();
      verifyNever(() => repo.clear());
      clock.advance(const Duration(seconds: 59));
      vm.checkExpiry();
      expect(vm.phase, HoldPhase.expired);
      expect(vm.expired, isTrue);
      expect(vm.cart?.items, isEmpty);
      expect(vm.canPay, isFalse);
      verify(() => repo.clear()).called(1);
      vm.checkExpiry();
      verifyNever(() => repo.clear());
    });

    test('arka plandan dönüşte süre geçmişse açılışta hemen boşaltılır', () async {
      clock.advance(const Duration(minutes: 6));
      final vm = build();
      await vm.load();
      expect(vm.expired, isTrue);
      verify(() => repo.clear()).called(1);
    });

    test('resync sunucudaki yeni bitişi kullanır', () async {
      final vm = build();
      await vm.load();
      when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow.add(const Duration(minutes: 2)))));
      await vm.resync();
      expect(vm.remaining, const Duration(minutes: 2));
    });

    test('halka ilerlemesi kalan / toplam', () async {
      final vm = build();
      await vm.load();
      clock.advance(const Duration(seconds: 150));
      expect(vm.holdProgress, closeTo(.5, .001));
    });
  });

  group('ödeme', () {
    test('kart ekranı kayıt ve tutarla açılır; başarı → success, aynı idempotency anahtarı tekrar kullanılmaz', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'o1')));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.success));
      final vm = build();
      await vm.load();
      final o = await vm.checkout();
      expect(o.kind, PaymentOutcome.success);
      verify(
        () => repo.checkout(
          discountId: 'dsc-ogrenci',
          useCoupon: true,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      final request = verify(() => payment.pay(captureAny())).captured.single as PaymentRequest;
      // Sunucu tutarı yoksa (mock) sepet toplamı; tek kalemde başlık.
      expect((request.registrationId, request.amount, request.title), ('o1', 20, 'Bayan Günlük Giriş'));
      expect(vm.paying, isFalse);
    });

    test('sunucunun hizmet bedeli öncelikli; vazgeçince onaylı sayılır (anahtar yenilenir), red gerekçesi taşınır', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'o1', amount: 25)));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.cancelled));
      final vm = build();
      await vm.load();
      expect((await vm.checkout()).kind, PaymentOutcome.cancelled);
      expect((verify(() => payment.pay(captureAny())).captured.single as PaymentRequest).amount, 25);
      clock.advance(const Duration(seconds: 1)); // anahtar saatten üretilir

      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.failed, message: 'Reddedildi', closed: true));
      final declined = await vm.checkout();
      expect((declined.kind, declined.message, declined.confirmed), (PaymentOutcome.failed, 'Reddedildi', true));
      final keys = verify(
        () => repo.checkout(
          discountId: any(named: 'discountId'),
          useCoupon: any(named: 'useCoupon'),
          idempotencyKey: captureAny(named: 'idempotencyKey'),
        ),
      ).captured;
      expect(keys.toSet(), hasLength(2));
    });

    test('sunucu hatasında aynı anahtarla yeniden denenir', () async {
      stubCheckout(const Failure(ServerException()));
      final vm = build();
      await vm.load();
      final o1 = await vm.checkout();
      clock.advance(const Duration(seconds: 3));
      await vm.checkout();
      expect(o1.kind, PaymentOutcome.failed);
      expect(o1.error, isA<ServerException>());
      final keys = verify(
        () => repo.checkout(
          discountId: any(named: 'discountId'),
          useCoupon: any(named: 'useCoupon'),
          idempotencyKey: captureAny(named: 'idempotencyKey'),
        ),
      ).captured;
      expect(keys.toSet(), hasLength(1));
    });

    test('status=paid → ödeme sayfası açılmadan başarı', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'o1', status: CheckoutStatus.paid)));
      final vm = build();
      await vm.load();
      expect((await vm.checkout()).kind, PaymentOutcome.success);
      verifyNever(() => payment.pay(any()));
    });
  });

  group('bekleme listesi kalemi (yer tutulamadı)', () {
    test('sayaç yok ve süre dolmaz; onay kutusu işaretlenene kadar onaylanamaz', () async {
      when(() => repo.cart()).thenAnswer(
        (_) async => const Success(CartSnapshot(cart: Cart(items: [CartItem(id: 'crt-1', title: 'Kurs', price: 100, waitlist: true)]), deadline: null)),
      );
      when(() => repo.setWaitlistConsent(any(), value: any(named: 'value'))).thenReturn(null);
      final vm = build();
      await vm.load();
      expect(vm.phase, HoldPhase.none);
      expect(vm.allWaitlist, isTrue);
      expect(vm.needsWaitlistConsent, isTrue);
      expect(vm.canPay, isFalse);

      clock.advance(const Duration(minutes: 10));
      vm.checkExpiry();
      expect(vm.expired, isFalse);
      verifyNever(() => repo.clear());

      vm.setWaitlistConsent(value: true);
      verify(() => repo.setWaitlistConsent('crt-1', value: true)).called(1);
      expect(vm.waitlistConsent, isTrue);
      expect(vm.canPay, isTrue);
    });
  });
}
