import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/cart_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

class _MockCartService extends Mock implements CartService {}

void main() {
  setUpAll(() => registerFallbackValue(const ApplicationSubmission(programId: '', participantId: '')));

  group('HoldClock', () {
    test('cihaz saati sunucudan farklı olsa da kalan süre korunur', () {
      final clock = FakeClock(DateTime.utc(2026, 10, 16, 9)); // cihaz 6 saat geride
      final hold = HoldClock(now: clock.call);
      final d = hold.sync(expiresAt: DateTime.utc(2026, 10, 16, 15, 5), serverTime: DateTime.utc(2026, 10, 16, 15));
      expect(d, DateTime.utc(2026, 10, 16, 9, 5));
    });

    test('yeniden senkronda süre uzatılmaz, reset ile kurulur', () {
      final clock = FakeClock(kNow);
      final hold = HoldClock(now: clock.call);
      final server = DateTime.utc(2026, 10, 16, 15);
      hold.sync(expiresAt: server.add(const Duration(minutes: 5)), serverTime: server);
      clock.advance(const Duration(minutes: 2));
      // Mock/önbellek yine 5 dk dese de kalan 3 dk korunur.
      final again = hold.sync(expiresAt: server.add(const Duration(minutes: 5)), serverTime: server);
      expect(again, kNow.add(const Duration(minutes: 5)));
      // Sunucu daha az derse o geçerli.
      final less = hold.sync(expiresAt: server.add(const Duration(minutes: 1)), serverTime: server);
      expect(less, clock.value.add(const Duration(minutes: 1)));
      final reset = hold.sync(expiresAt: server.add(const Duration(minutes: 5)), serverTime: server, reset: true);
      expect(reset, clock.value.add(const Duration(minutes: 5)));
    });

    test('süresi geçmiş rezerv yenisiyle değiştirilir; expiresAt yoksa temizlenir', () {
      final clock = FakeClock(kNow);
      final hold = HoldClock(now: clock.call);
      hold.sync(expiresAt: kNow.add(const Duration(minutes: 1)), serverTime: kNow);
      clock.advance(const Duration(minutes: 2));
      expect(
        hold.sync(expiresAt: kNow.add(const Duration(minutes: 7)), serverTime: kNow.add(const Duration(minutes: 2))),
        clock.value.add(const Duration(minutes: 5)),
      );
      expect(hold.sync(expiresAt: null), isNull);
      expect(hold.deadline, isNull);
    });
  });

  group('CartRepositoryImpl', () {
    const sub = ApplicationSubmission(programId: 'i', participantId: 'p', sessionId: 's', swimConfirmed: true);
    final server = DateTime.utc(2026, 10, 16, 15);
    late _MockCartService service;
    late FakeClock clock;
    late CartRepositoryImpl repo;

    void stubCheckout() => when(
      () => service.checkout(
        discountId: any(named: 'discountId'),
        useCoupon: any(named: 'useCoupon'),
        idempotencyKey: any(named: 'idempotencyKey'),
        joinWaitlist: any(named: 'joinWaitlist'),
      ),
    ).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'o', status: CheckoutStatus.paid)));

    bool lastJoinWaitlist() => verify(
      () => service.checkout(
        discountId: any(named: 'discountId'),
        useCoupon: any(named: 'useCoupon'),
        idempotencyKey: any(named: 'idempotencyKey'),
        joinWaitlist: captureAny(named: 'joinWaitlist'),
      ),
    ).captured.last as bool;

    setUp(() {
      service = _MockCartService();
      clock = FakeClock(kNow);
      repo = CartRepositoryImpl(service, clock: HoldClock(now: clock.call));
      when(() => service.removeItem(any())).thenAnswer((_) async => const Success(null));
    });

    test('hold önce sepetteki kalemi bırakır (tek kayıt); rezerv bitişi korunur; boş sepet bitişi temizler', () async {
      when(() => service.hold(sub)).thenAnswer(
        (_) async => Success(CartHold(cartItemId: 'c', expiresAt: server.add(const Duration(minutes: 5)), serverTime: server)),
      );
      when(() => service.cart()).thenAnswer(
        (_) async => Success(Cart(items: const [kCartItem], expiresAt: server.add(const Duration(minutes: 5)), serverTime: server)),
      );
      await repo.hold(sub);
      verifyInOrder([() => service.cart(), () => service.removeItem('crt-1'), () => service.hold(sub)]);
      clock.advance(const Duration(seconds: 30));
      final snap = (await repo.cart()).dataOrNull!;
      expect(snap.deadline, kNow.add(const Duration(minutes: 5)));

      when(() => service.cart()).thenAnswer((_) async => const Success(Cart()));
      expect((await repo.cart()).dataOrNull!.deadline, isNull);
    });

    test('belge yüklenerek tutulan kalem belge incelemesine girer; belgesizde girmez', () async {
      const withDocument = ApplicationSubmission(programId: 'i', participantId: 'p', documents: {'sart-1': 'belge-1'});
      when(() => service.hold(withDocument)).thenAnswer((_) async => const Success(CartHold(cartItemId: 'crt-1')));
      when(() => service.hold(sub)).thenAnswer((_) async => const Success(CartHold(cartItemId: 'crt-1')));
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart(items: [kCartItem])));
      await repo.hold(withDocument);
      expect((await repo.cart()).dataOrNull!.cart.items.single.documentReview, isTrue);
      await repo.hold(sub);
      expect((await repo.cart()).dataOrNull!.cart.items.single.documentReview, isFalse);
    });

    test('bırakma başarısızsa yer tutulmaz', () async {
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart(items: [kCartItem])));
      when(() => service.removeItem(any())).thenAnswer((_) async => const Failure(ServerException(statusCode: 500)));
      expect(await repo.hold(sub), isA<Failure<CartHold>>());
      verifyNever(() => service.hold(any()));
    });

    test('veli eşliği: ilk kalem silinince sunucu grubu da siler; ikincinin 404\'ü engel değil, yer tutulur', () async {
      const kid = CartItem(id: 'k-cocuk', title: 'Kurs', escort: Escort.child);
      const parent = CartItem(id: 'k-veli', title: 'Veli', escort: Escort.parent);
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart(items: [kid, parent])));
      when(() => service.removeItem('k-veli')).thenAnswer((_) async => const Failure(NotFoundException()));
      when(() => service.hold(sub)).thenAnswer(
        (_) async => Success(CartHold(cartItemId: 'c', expiresAt: server.add(const Duration(minutes: 5)), serverTime: server)),
      );
      expect(await repo.hold(sub), isA<Success<CartHold>>());
      verifyInOrder([() => service.removeItem('k-cocuk'), () => service.removeItem('k-veli'), () => service.hold(sub)]);
    });

    test('kalem sunucuda zaten yoksa (404) yerel bekleme kaydı da düşer', () async {
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart()));
      when(() => service.hold(sub)).thenAnswer((_) async => Success(CartHold(cartItemId: 'crt-1', serverTime: server, waitlist: true)));
      await repo.hold(sub);
      when(() => service.removeItem('crt-1')).thenAnswer((_) async => const Failure(NotFoundException()));
      expect(await repo.removeItem('crt-1'), isA<Failure<void>>());
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart(items: [kCartItem])));
      expect((await repo.cart()).dataOrNull!.cart.items.single.waitlist, isFalse);
    });

    test('yer tutulamayan kalem: sayaç yok; bekleme onayı yoksa onayda beklemeye düşülmez', () async {
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart()));
      when(() => service.hold(sub)).thenAnswer((_) async => Success(CartHold(cartItemId: 'crt-1', serverTime: server, waitlist: true)));
      await repo.hold(sub);
      when(() => service.cart()).thenAnswer(
        (_) async => Success(Cart(items: const [kCartItem], expiresAt: server.add(const Duration(minutes: 5)), serverTime: server)),
      );
      final snap = (await repo.cart()).dataOrNull!;
      expect(snap.deadline, isNull);
      expect(snap.cart.items.single.waitlist, isTrue);
      expect(snap.cart.items.single.waitlistConsent, isFalse);

      stubCheckout();
      await repo.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k');
      expect(lastJoinWaitlist(), isFalse);
    });

    test('bekleme onayı (başvuruda ya da sepette) → beklemeyeDus', () async {
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart()));
      when(() => service.hold(any())).thenAnswer((_) async => Success(CartHold(cartItemId: 'crt-1', serverTime: server, waitlist: true)));
      await repo.hold(sub.copyWith(waitlistConsent: true));
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart(items: [kCartItem])));
      expect((await repo.cart()).dataOrNull!.cart.items.single.waitlistConsent, isTrue);
      stubCheckout();
      await repo.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k');
      expect(lastJoinWaitlist(), isTrue);

      // Sepette sonradan onay: kalem sunucudan KONTENJAN_DOLDU olarak gelir.
      when(() => service.cart()).thenAnswer((_) async => const Success(Cart(items: [CartItem(id: 'crt-2', title: 'x', waitlist: true)])));
      await repo.cart();
      await repo.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k2');
      expect(lastJoinWaitlist(), isFalse);
      repo.setWaitlistConsent('crt-2', value: true);
      await repo.checkout(discountId: null, useCoupon: false, idempotencyKey: 'k3');
      expect(lastJoinWaitlist(), isTrue);
    });

    test('kupon önizlemesi: program ve çocuk kimliği servise aynen geçer (kuponun kapsamı onlardan çözülür)', () async {
      when(
        () => service.verifyCoupon(
          any(),
          amount: any(named: 'amount'),
          programId: any(named: 'programId'),
          childId: any(named: 'childId'),
        ),
      ).thenAnswer((_) async => const Success(CouponCheck(valid: true, discount: 30)));
      final r = await repo.verifyCoupon('K', amount: 300, programId: 'prg-1', childId: 'chd-1');
      expect(r.dataOrNull?.discount, 30);
      verify(() => service.verifyCoupon('K', amount: 300, programId: 'prg-1', childId: 'chd-1')).called(1);
    });
  });
}
