import 'dart:async';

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

  /// Onay yanıtı elle verilir: onay sürerken olanlar için.
  Completer<ApiResult<CheckoutResult>> holdCheckout() {
    final confirm = Completer<ApiResult<CheckoutResult>>();
    when(
      () => repo.checkout(
        discountId: any(named: 'discountId'),
        useCoupon: any(named: 'useCoupon'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) => confirm.future);
    return confirm;
  }

  void stubCoupon(CouponCheck c) => when(
    () => repo.verifyCoupon(
      any(),
      amount: any(named: 'amount'),
      programId: any(named: 'programId'),
      childId: any(named: 'childId'),
    ),
  ).thenAnswer((_) async => Success(c));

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
      expect(vm.useBalance, isTrue);
      expect(vm.subtotal, 100);
      expect(vm.discountAmount, 50);
      expect(vm.balanceAmount, 30);
      expect(vm.total, 20);
    });

    test('onaysız indirim seçilemez; "indirim kullanma" ve kupon kapatma', () async {
      final vm = build();
      await vm.load();
      vm.selectDiscount('dsc-kardes');
      expect(vm.discountId, 'dsc-ogrenci');
      vm.selectDiscount(null);
      expect(vm.total, 70);
      vm.setUseBalance(value: false);
      expect(vm.total, 100);
    });

    test('kupon kodu: geçerliyse indirim önce koddan, bakiye kalandan; kod onaylamaya gider, kaldırılabilir', () async {
      stubCoupon(const CouponCheck(valid: true, discount: 40, leftover: 60, leftoverToBalance: true));
      final vm = build();
      await vm.load();
      expect(vm.couponLeftover, 0);
      expect(await vm.applyCouponCode(' genc40 '), isNull);
      expect((vm.couponLeftover, vm.couponLeftoverToBalance), (60, true));
      // Kendi kaydı: kapsam için program gider, çocuk yok.
      verify(() => repo.verifyCoupon('genc40', amount: 100, programId: 'itm-fethiye-gunluk')).called(1);
      expect(vm.couponCode, 'genc40');
      expect(vm.couponCodeAmount, 40, reason: '100 − 50 indirim = 50; kod 40');
      expect(vm.balanceAmount, 10, reason: 'bakiye 30, kalan 10');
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
      expect(vm.couponLeftover, 0);
      expect(vm.total, 20);
    });

    test('kupon kodu geçersizse sunucunun sebebi döner, kod uygulanmaz', () async {
      stubCoupon(const CouponCheck(valid: false, message: 'Kuponun geçerlilik süresi dolmuş.'));
      final vm = build();
      await vm.load();
      final p = await vm.applyCouponCode('ESKI');
      expect((p?.isInvalidCoupon, p?.message, p?.error), (true, 'Kuponun geçerlilik süresi dolmuş.', null));
      expect(vm.couponCode, isNull);
      expect(vm.total, 20);
    });

    test('kupon geçersiz, sebep yok: invalid (mesajsız) → ekranda kupon uyarısı', () async {
      stubCoupon(const CouponCheck(valid: false));
      final vm = build();
      await vm.load();
      final p = await vm.applyCouponCode('YOK');
      expect((p?.isInvalidCoupon, p?.message), (true, null));
    });

    void stubCouponFailure(AppException e) => when(
      () => repo.verifyCoupon(
        any(),
        amount: any(named: 'amount'),
        programId: any(named: 'programId'),
        childId: any(named: 'childId'),
      ),
    ).thenAnswer((_) async => Failure(e));

    for (final (name, e, invalid) in [
      ('kupon.gecersiz 400', const ValidationException(code: 'kupon.gecersiz', serverMessage: 'Kupon bulunamadı.'), true),
      ('kupon.kullanilmis', const ConflictException(code: 'kupon.kullanilmis'), true),
      ('kodsuz 400', const ValidationException(), true),
      ('çocuk 403 veli_gerekli', const ForbiddenException(code: 'cocuk.veli_gerekli', serverMessage: 'Veli gerekli'), false),
      ('çocuk 403 izin_kapali', const ForbiddenException(code: 'cocuk.izin_kapali'), false),
      ('ağ hatası', const NetworkException(), false),
      ('sunucu hatası', const ServerException(), false),
    ]) {
      test('kupon isteği düşerse: $name → ${invalid ? 'kupon uyarısı' : 'ortak hata (kupon geçersiz denmez)'}', () async {
        stubCouponFailure(e);
        final vm = build();
        await vm.load();
        final p = await vm.applyCouponCode('KOD');
        expect(p, isNotNull);
        expect(p!.isInvalidCoupon, invalid);
        if (invalid) {
          expect(p.error, isNull);
          expect(p.message, e.serverMessage);
        } else {
          expect(p.error, same(e));
          expect(p.message, isNull);
        }
        expect(vm.couponCode, isNull);
      });
    }

    test('kupon önizlemesi kodun uygulandığı kalemle: veli eşliğinde velinin fiyatı ve programı, çocuksuz', () async {
      const parent = CartItem(id: 'k-veli', title: 'Veli', itemId: 'prg-1', forSelf: true, price: 50, escort: Escort.parent);
      const kid = CartItem(id: 'k-cocuk', title: 'Kurs', itemId: 'prg-1', childId: 'chd-1', price: 300, escort: Escort.child);
      when(() => repo.cart()).thenAnswer(
        (_) async => Success(cartSnapshot(kNow.add(const Duration(minutes: 5)), items: const [kid, parent])),
      );
      stubCoupon(const CouponCheck(valid: true, discount: 30));
      final vm = build();
      await vm.load();
      expect(vm.subtotal, 350);
      expect(await vm.applyCouponCode('KURUM30'), isNull);
      verify(() => repo.verifyCoupon('KURUM30', amount: 50, programId: 'prg-1', childId: null)).called(1);
    });

    test('kupon tutarı ödenecekten büyük olamaz', () async {
      when(() => repo.coupons()).thenAnswer((_) async => const Success(CouponWallet(balance: 80)));
      final vm = build();
      await vm.load();
      expect(vm.balanceAmount, 50);
      expect(vm.total, 0);
    });

    test('bakiye işaretli gelir; kaldırılınca onaya bakiyeKullan: false gider', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'o', status: CheckoutStatus.paid)));
      final vm = build();
      await vm.load();
      expect((vm.balanceOffered, vm.useBalance, vm.balanceAmount, vm.balanceCovers), (true, true, 30, false));
      vm.setUseBalance(value: false);
      expect((vm.balanceOffered, vm.balanceAmount, vm.total), (true, 0, 50), reason: 'kutu durur, tutar düşmez');
      await vm.load();
      expect(vm.useBalance, isFalse, reason: 'yenilemede kişinin seçimi korunur');
      await vm.checkout();
      verify(
        () => repo.checkout(
          discountId: any(named: 'discountId'),
          useCoupon: false,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
    });

    test('bakiye tamamını karşılar: ödenecek 0, balanceCovers; kaldırılınca biter', () async {
      when(() => repo.coupons()).thenAnswer((_) async => const Success(CouponWallet(balance: 80)));
      final vm = build();
      await vm.load();
      expect((vm.balanceAmount, vm.total, vm.balanceCovers), (50, 0, true));
      vm.setUseBalance(value: false);
      expect((vm.total, vm.balanceCovers), (50, false));
    });

    test('hata sonrası bakiye seçimi değişirse yeni anahtarla denenir (gövde farklı)', () async {
      stubCheckout(const Failure(ServerException()));
      final vm = build();
      await vm.load();
      await vm.checkout();
      clock.advance(const Duration(seconds: 1));
      vm.setUseBalance(value: false);
      await vm.checkout();
      final keys = verify(
        () => repo.checkout(
          discountId: any(named: 'discountId'),
          useCoupon: any(named: 'useCoupon'),
          idempotencyKey: captureAny(named: 'idempotencyKey'),
        ),
      ).captured;
      expect(keys.toSet(), hasLength(2));
    });

    for (final (name, item, balance) in [
      ('bakiye 0', kCartItem, 0),
      ('ücretsiz', kCartItem.copyWith(price: 0), 30),
      ('yedek liste', kCartItem.copyWith(waitlist: true, waitlistConsent: true), 30),
      ('belge incelemesi', kCartItem.copyWith(documentReview: true), 30),
    ]) {
      test('bakiye sunulmaz: $name → kutu yok, tutardan düşülmez, bakiyeKullan: false', () async {
        when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow.add(const Duration(minutes: 5)), items: [item])));
        when(() => repo.discounts()).thenAnswer((_) async => const Success(<EligibleDiscount>[]));
        when(() => repo.coupons()).thenAnswer((_) async => Success(CouponWallet(balance: balance)));
        stubCheckout(const Success(CheckoutResult(orderId: 'o', status: CheckoutStatus.paid)));
        final vm = build();
        await vm.load();
        expect((vm.balanceOffered, vm.balanceAmount, vm.balanceCovers, vm.total), (false, 0, false, item.price));
        await vm.checkout();
        verify(
          () => repo.checkout(
            discountId: any(named: 'discountId'),
            useCoupon: false,
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).called(1);
      });
    }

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
    test('faz: active → low (≤60 sn) → expired; süre dolunca yalnız ekran değişir, yeri sunucu bırakır', () async {
      final vm = build();
      await vm.load();
      expect(vm.phase, HoldPhase.active);
      expect(vm.remaining, const Duration(minutes: 5));
      clock.advance(const Duration(minutes: 4, seconds: 1));
      expect(vm.phase, HoldPhase.low);
      vm.checkExpiry();
      expect(vm.expired, isFalse);
      clock.advance(const Duration(seconds: 59));
      vm.checkExpiry();
      expect(vm.phase, HoldPhase.expired);
      expect(vm.expired, isTrue);
      expect(vm.cart?.items, isEmpty);
      expect(vm.canPay, isFalse);
      vm.checkExpiry();
      verifyNever(() => repo.clear());
    });

    test('arka plandan dönüşte süre geçmişse açılışta hemen "süre doldu"; sunucuya silme gitmez', () async {
      clock.advance(const Duration(minutes: 6));
      final vm = build();
      await vm.load();
      expect(vm.expired, isTrue);
      expect(vm.cart?.items, isEmpty);
      verifyNever(() => repo.clear());
    });

    test('onay sürerken süre dolsa da sayaç dokunmaz: yer bırakılmaz, onay geçince ödeme açılır', () async {
      final confirm = holdCheckout();
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.success));
      final vm = build();
      await vm.load();
      clock.advance(const Duration(minutes: 4, seconds: 59));
      final pending = vm.checkout();
      clock.advance(const Duration(seconds: 2));
      vm.checkExpiry();
      expect(vm.expired, isFalse);
      expect(vm.phase, isNot(HoldPhase.expired), reason: 'onay sürerken "kontenjan serbest bırakıldı" denmez');
      expect(vm.cart?.items, hasLength(1));
      verifyNever(() => repo.clear());

      confirm.complete(const Success(CheckoutResult(orderId: 'o1')));
      expect((await pending).kind, PaymentOutcome.success);
      verify(() => payment.pay(any())).called(1);
      verifyNever(() => repo.clear());
    });

    test('onay onaysız hatayla dönerse süre dolmuşsa ekran "süre doldu"ya geçer', () async {
      final confirm = holdCheckout();
      final vm = build();
      await vm.load();
      clock.advance(const Duration(minutes: 4, seconds: 59));
      final pending = vm.checkout();
      clock.advance(const Duration(seconds: 2));
      expect(vm.phase, HoldPhase.low);

      confirm.complete(const Failure(NetworkException()));
      expect((await pending).confirmed, isFalse);
      expect(vm.phase, HoldPhase.expired, reason: 'onay bitti: sayaç yine yerel süreye bakar');
      vm.checkExpiry();
      expect((vm.phase, vm.expired), (HoldPhase.expired, true));
      verifyNever(() => repo.clear());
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
      expect(request.balanceDeduction, 30);
      expect(vm.paying, isFalse);
    });

    test('sunucunun hizmet bedeli öncelikli; vazgeçince onaylı sayılır (anahtar yenilenir), red gerekçesi taşınır', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'o1', amount: 25, balanceDeduction: 15)));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.cancelled));
      final vm = build();
      await vm.load();
      expect((await vm.checkout()).kind, PaymentOutcome.cancelled);
      final sent = verify(() => payment.pay(captureAny())).captured.single as PaymentRequest;
      expect((sent.amount, sent.balanceDeduction), (25, 15), reason: 'ikisi de sunucudan');
      clock.advance(const Duration(seconds: 1)); // anahtar saatten üretilir

      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.failed, message: 'Reddedildi', closed: true));
      final declined = await vm.checkout();
      // Banka reddi ödeme ekranından gelir: "ödeme başlatılamadı" değildir, gerekçe önde kalır.
      expect(
        (declined.kind, declined.message, declined.confirmed, declined.notStarted),
        (PaymentOutcome.failed, 'Reddedildi', true, false),
      );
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

    test('onay geçti, ödeme başlatılamadı (status=failed) → onaylı hata: kart açılmaz, çıkışta yer bırakılmaz', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'o1', status: CheckoutStatus.failed)));
      final vm = build();
      await vm.load();
      final o = await vm.checkout();
      expect(
        (o.kind, o.confirmed, o.notStarted, o.unpaidLeft, o.message, o.error),
        (PaymentOutcome.failed, true, true, false, null, null),
      );
      verifyNever(() => payment.pay(any()));
      vm.releaseOnLeave();
      verifyNever(() => repo.clear());
    });

    test('ödeme başlatılamadı, eşlikte öteki kayıt da bekliyor → kalan ödeme bildirilir, gerekçe korunur', () async {
      stubCheckout(
        const Success(
          CheckoutResult(orderId: 'o1', status: CheckoutStatus.failed, message: 'Tutar sıfır.', moreOrderIds: ['veli']),
        ),
      );
      final vm = build();
      await vm.load();
      final o = await vm.checkout();
      expect(
        (o.kind, o.confirmed, o.notStarted, o.unpaidLeft, o.message),
        (PaymentOutcome.failed, true, true, true, 'Tutar sıfır.'),
      );
      verifyNever(() => payment.pay(any()));
    });

    test('veli eşliği: iki kayıt kart bekliyor → sırayla ödenir; ikincinin tutarı ekranda sunucudan', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'cocuk', amount: 60, moreOrderIds: ['veli'])));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.success));
      final vm = build();
      await vm.load();
      final o = await vm.checkout();
      expect((o.kind, o.unpaidLeft), (PaymentOutcome.success, false));
      final requests = verify(() => payment.pay(captureAny())).captured.cast<PaymentRequest>();
      expect([for (final r in requests) (r.registrationId, r.amount, r.step, r.steps)], [('cocuk', 60, 1, 2), ('veli', null, 2, 2)]);
    });

    test('veli eşliği: ikinci ödemeden vazgeçilirse kalan ödeme bildirilir; red (kayıt kapandı) bildirilmez', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'cocuk', moreOrderIds: ['veli'])));
      final results = [const PaymentResult(PaymentOutcome.success), const PaymentResult(PaymentOutcome.cancelled)];
      when(() => payment.pay(any())).thenAnswer((_) async => results.removeAt(0));
      final vm = build();
      await vm.load();
      final o = await vm.checkout();
      expect((o.kind, o.confirmed, o.unpaidLeft), (PaymentOutcome.cancelled, true, true));
      expect((verify(() => payment.pay(captureAny())).captured.first as PaymentRequest).amount, isNull, reason: 'sepet toplamı iki kaydın toplamı');

      clock.advance(const Duration(seconds: 1));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.failed, message: 'Reddedildi', closed: true));
      final declined = await vm.checkout();
      expect((declined.kind, declined.unpaidLeft), (PaymentOutcome.failed, false));
    });

    test('kardeş indirimi: önce öteki kayıt ödenmeli → sunucunun gerekçesi, Başvurularım; veli eşliği uyarısı yok', () async {
      stubCheckout(const Success(CheckoutResult(orderId: 'indirimli', moreOrderIds: ['tam'])));
      const why = 'Kardeş indirimi Yüzme kaydına bağlı. Önce o kaydın ödemesini tamamlayın.';
      when(() => payment.pay(any())).thenAnswer(
        (_) async => const PaymentResult(PaymentOutcome.failed, message: why, code: PaymentResult.siblingFirstCode),
      );
      final vm = build();
      await vm.load();
      final o = await vm.checkout();
      expect((o.kind, o.confirmed, o.unpaidLeft, o.message), (PaymentOutcome.failed, true, false, why));
      verify(() => payment.pay(any())).called(1);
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

  group('ekrandan çıkış (tek tek satın alma)', () {
    test('ödemeye geçmeden çıkılırsa ayrılan yer bir kez bırakılır', () async {
      final vm = build();
      await vm.load();
      vm.releaseOnLeave();
      vm.releaseOnLeave();
      verify(() => repo.clear()).called(1);
    });

    test('ödeme sürerken ve onay geçtikten sonra bırakılmaz', () async {
      final paid = Completer<PaymentResult>();
      stubCheckout(const Success(CheckoutResult(orderId: 'o1')));
      when(() => payment.pay(any())).thenAnswer((_) => paid.future);
      final vm = build();
      await vm.load();
      final pending = vm.checkout();
      await Future<void>.delayed(Duration.zero);
      vm.releaseOnLeave();
      verifyNever(() => repo.clear());

      paid.complete(const PaymentResult(PaymentOutcome.cancelled));
      expect((await pending).confirmed, isTrue);
      vm.releaseOnLeave();
      verifyNever(() => repo.clear());
    });

    test('ödeme hata verse de bırakılmaz (onayla geçmiş olabilir); süre dolduysa çıkışta da bırakılmaz', () async {
      stubCheckout(const Failure(ConflictException(code: 'kontenjan')));
      final vm = build();
      await vm.load();
      expect((await vm.checkout()).confirmed, isFalse);
      vm.releaseOnLeave();
      verifyNever(() => repo.clear());

      final expired = build();
      await expired.load();
      clock.advance(const Duration(minutes: 6));
      expired.checkExpiry();
      expect(expired.expired, isTrue);
      expired.releaseOnLeave();
      verifyNever(() => repo.clear());
    });

    test('boş ekrandan çıkışta sunucuya gidilmez', () async {
      when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow, items: const [])));
      final vm = build();
      await vm.load();
      vm.releaseOnLeave();
      verifyNever(() => repo.clear());
    });
  });
}
