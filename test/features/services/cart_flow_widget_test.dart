import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view/cart_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view_model/cart_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/widgets/cart_totals.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/widgets/coupon_code.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

void main() {
  late MockCartRepository repo;
  late MockPaymentLauncher payment;
  late FakeClock clock;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerPaymentFallback();
  });

  setUp(() {
    repo = MockCartRepository();
    payment = MockPaymentLauncher();
    clock = FakeClock(kNow);
    when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow.add(const Duration(minutes: 5)))));
    when(() => repo.discounts()).thenAnswer((_) async => const Success([kStudent, kSibling]));
    when(() => repo.coupons()).thenAnswer((_) async => const Success(kWallet));
    when(() => repo.clear()).thenAnswer((_) async => const Success<void>(null));
  });

  Future<GoRouter> pumpCart(WidgetTester tester, {bool fromPools = false}) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: fromPools ? Routes.pools : Routes.purchase,
      routes: [
        GoRoute(
          path: Routes.purchase,
          builder: (_, _) => CartView(
            createViewModel: () => CartViewModel(repo, payment: payment, now: clock.call),
          ),
        ),
        GoRoute(
          path: Routes.applications,
          builder: (_, _) => const Scaffold(body: Text('basvurular-ekrani')),
        ),
        GoRoute(
          path: Routes.pools,
          builder: (_, _) => const Scaffold(body: Text('havuzlar-ekrani')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: router,
      ),
    );
    if (fromPools) {
      await tester.pump();
      unawaited(router.push(Routes.purchase));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return router;
  }

  /// Sahte saati ve zamanlayıcıları birlikte ilerletir.
  Future<void> tick(WidgetTester tester, Duration d) async {
    clock.advance(d);
    await tester.pump(const Duration(seconds: 1));
  }

  void stubCheckout(Future<ApiResult<CheckoutResult>> Function() answer) => when(
    () => repo.checkout(
      discountId: any(named: 'discountId'),
      useCoupon: any(named: 'useCoupon'),
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).thenAnswer((_) => answer());

  /// Onay geçti, ödeme başlatılamadı: ekran Başvurularım'a geçer, kart açılmaz, yer bırakılmaz.
  Future<void> payNotStarted(WidgetTester tester, CheckoutResult r) async {
    stubCheckout(() async => Success(r));
    await pumpCart(tester);
    await tester.tap(find.text('Ödemeye geç · 20,00 ₺'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('basvurular-ekrani'), findsOneWidget);
    verifyNever(() => payment.pay(any()));
    verifyNever(() => repo.clear());
  }

  testWidgets('satın al: sayaç, indirim/kupon toplamları ve süre dolunca "süre doldu" (yeri sunucu bırakır)', (tester) async {
    await pumpCart(tester);

    expect(find.text('Kontenjanın ayrıldı'), findsOneWidget);
    expect(find.text('05:00'), findsOneWidget);
    expect(find.text('Bayan Günlük Giriş'), findsOneWidget);
    expect(find.text('Öğrenci indirimi'), findsOneWidget);
    expect(find.text('Ödemeye geç · 20,00 ₺'), findsOneWidget);

    await tester.tap(find.text('İndirim kullanma'));
    await tester.pump();
    expect(find.text('Ödemeye geç · 70,00 ₺'), findsOneWidget);

    // Kupon kodu satırı bakiye anahtarını aşağı itti: liste kaydırılınca çizilir.
    await tester.scrollUntilVisible(
      find.byType(Switch),
      120,
      scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first,
    );
    await tester.pump();
    expect(find.text('Kupon kodu'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('Ödemeye geç · 100,00 ₺'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pump();

    await tick(tester, const Duration(minutes: 4, seconds: 10));
    expect(find.text('Acele et!'), findsOneWidget);
    expect(find.text('00:50'), findsOneWidget);

    await tick(tester, const Duration(seconds: 60));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Süre doldu'), findsOneWidget);
    expect(find.text('Seansı yeniden seç'), findsOneWidget);
    expect(find.text('Bayan Günlük Giriş'), findsNothing);

    await tester.tap(find.text('Seansı yeniden seç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('havuzlar-ekrani'), findsOneWidget);
    verifyNever(() => repo.clear());
  });

  testWidgets('ödeme başarılı → Başvurularım\'a gider', (tester) async {
    when(
      () => repo.checkout(
        discountId: any(named: 'discountId'),
        useCoupon: any(named: 'useCoupon'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'o1')));
    when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.success));
    await pumpCart(tester);

    await tester.tap(find.text('Ödemeye geç · 20,00 ₺'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('basvurular-ekrani'), findsOneWidget);
    expect(find.text('Ödemen alındı, başvurun onaylandı.'), findsOneWidget);
    verify(
      () => repo.checkout(
        discountId: 'dsc-ogrenci',
        useCoupon: true,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
    verifyNever(() => repo.clear());
  });

  testWidgets('ücretsiz kayıt: ekranda ödeme sözü yok, düğme "Kaydı tamamla", sonuç "Kaydın tamamlandı"', (tester) async {
    const free = CartItem(id: 'k-ucretsiz', title: 'Okçuluk Atölyesi', forSelf: true, price: 0);
    when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow.add(const Duration(minutes: 5)), items: [free])));
    when(() => repo.discounts()).thenAnswer((_) async => const Success(<EligibleDiscount>[]));
    when(() => repo.coupons()).thenAnswer((_) async => const Success(CouponWallet()));
    when(
      () => repo.checkout(
        discountId: any(named: 'discountId'),
        useCoupon: any(named: 'useCoupon'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'o1')));
    when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.success));
    await pumpCart(tester);

    expect(find.text('Kayıt onayı'), findsOneWidget);
    expect(find.text('Satın al'), findsNothing);
    expect(find.text('Sanal POS · 3D Secure ile güvenli ödeme'), findsNothing);
    expect(find.textContaining('Ödemeye geç'), findsNothing);

    await tester.tap(find.text('Kaydı tamamla'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // Sonuç sayfası: büyük onay kartı; kapanınca Başvurularım.
    expect(find.byKey(const ValueKey('registration-result-done')), findsOneWidget);
    expect(find.text('Kaydın tamamlandı'), findsOneWidget);
    expect(find.text('Okçuluk Atölyesi için kaydın kesinleşti.'), findsOneWidget);
    expect(find.text('Ücretsiz · yerin ayrıldı'), findsOneWidget);
    expect(find.textContaining('Ödeme'), findsNothing);
    await tester.tap(find.text('Başvurularım'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('basvurular-ekrani'), findsOneWidget);
  });

  testWidgets('onay geçti, ödeme başlatılamadı → Başvurularım\'a gider, ödemenin orada olduğu söylenir', (tester) async {
    await payNotStarted(tester, const CheckoutResult(orderId: 'o1', status: CheckoutStatus.failed));
    expect(find.text("Kaydın oluşturuldu ama ödeme başlatılamadı. Süre dolmadan Başvurularım'dan ödeyebilirsin."), findsOneWidget);
    expect(find.text('Ödeme başlatılamadı. Tekrar dener misin?'), findsNothing);
  });

  // API hatasının ProblemDetails başlığı (500).
  const serverError = 'Beklenmeyen bir hata oluştu.';

  testWidgets('ödeme başlatılamadı, sunucu gerekçe verdi → önce kaydın oluştuğu söylenir', (tester) async {
    final l = lookupAppLocalizations(const Locale('tr'));
    await payNotStarted(
      tester,
      const CheckoutResult(orderId: 'o1', status: CheckoutStatus.failed, message: serverError),
    );
    expect(find.text('${l.svcPayNotStarted} $serverError'), findsOneWidget);
  });

  testWidgets('ödeme başlatılamadı, veli eşliğinde öteki kayıt da bekliyor → kalan ödeme de söylenir', (tester) async {
    final l = lookupAppLocalizations(const Locale('tr'));
    await payNotStarted(
      tester,
      const CheckoutResult(orderId: 'o1', status: CheckoutStatus.failed, message: serverError, moreOrderIds: ['veli']),
    );
    expect(find.text('${l.svcPayNotStarted} $serverError ${l.svcPayMoreDue}'), findsOneWidget);
  });

  testWidgets('onay sürerken geri çalışmaz (başlık, sistem, kaydırma); sonuç gelince çıkılır', (tester) async {
    final confirm = Completer<ApiResult<CheckoutResult>>();
    stubCheckout(() => confirm.future);
    await pumpCart(tester, fromPools: true);
    await tester.pump(const Duration(milliseconds: 400)); // kaydırma, açılış geçişi bitince açılır
    final route = ModalRoute.of(tester.element(find.byType(CartView)))!;
    expect(route.popGestureEnabled, isTrue);
    await tester.tap(find.text('Ödemeye geç · 20,00 ₺'));
    await tester.pump();
    expect(route.popGestureEnabled, isFalse, reason: 'iOS kaydırması ve öngörülü geri kapalı');

    // Geri işleseydi alttaki ekran görünür, kapanış geçişi (450 ms) bitince satın alma ekranı kalmazdı.
    Future<void> stillHere(String how) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('havuzlar-ekrani'), findsNothing, reason: how);
      expect(find.text('Bayan Günlük Giriş'), findsOneWidget, reason: how);
    }

    await tester.tap(find.bySemanticsLabel('Geri'));
    await stillHere('başlıktaki geri');
    await tester.binding.handlePopRoute();
    await stillHere('sistem geri');
    verifyNever(() => repo.clear());

    confirm.complete(const Failure(ServerException()));
    await tester.pump();
    expect(route.popGestureEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('havuzlar-ekrani'), findsOneWidget);
    expect(find.text('Bayan Günlük Giriş'), findsNothing);
    verifyNever(() => repo.clear());
  });

  testWidgets('onay sürerken gelen sonuç Başvurularım\'a götürür (geri kilidi engellemez)', (tester) async {
    final confirm = Completer<ApiResult<CheckoutResult>>();
    stubCheckout(() => confirm.future);
    await pumpCart(tester, fromPools: true);
    await tester.tap(find.text('Ödemeye geç · 20,00 ₺'));
    await tester.pump();
    confirm.complete(const Success(CheckoutResult(orderId: 'o1', status: CheckoutStatus.paid)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('basvurular-ekrani'), findsOneWidget);
    verifyNever(() => repo.clear());
  });

  // Sunucu kupon kodunu veli eşliğinde yalnız velinin kalemine uygular; veli ücretsizse kod düşer.
  for (final (fee, couponRow) in [(0, findsNothing), (50, findsOneWidget)]) {
    testWidgets('veli eşliği: velinin kalemi $fee ₺ → kupon kodu satırı ${fee > 0 ? 'var' : 'yok'}', (tester) async {
      const kid = CartItem(id: 'k-cocuk', title: 'Kurs', childId: 'chd-1', price: 300, escort: Escort.child);
      final parent = CartItem(id: 'k-veli', title: 'Veli', forSelf: true, price: fee, escort: Escort.parent);
      final snapshot = cartSnapshot(kNow.add(const Duration(minutes: 5)), items: [kid, parent]);
      when(() => repo.cart()).thenAnswer((_) async => Success(snapshot));
      when(() => repo.discounts()).thenAnswer((_) async => const Success(<EligibleDiscount>[]));
      when(() => repo.coupons()).thenAnswer((_) async => const Success(CouponWallet()));
      await pumpCart(tester);
      expect(find.byType(CartTotals), findsOneWidget);
      expect(find.byType(CouponCodeRow), couponRow);
    });
  }

  group('belge incelemesi (proje kararı 0013)', () {
    const title = 'Başvurun alındı, belgelerin inceleniyor';
    const later = "Belgeler uygun bulununca ödeme adımı açılır; ödemeyi Başvurularım'dan yaparsın.";
    const body = "Bayan Günlük Giriş başvurun alındı. İnceleme sonucunu Başvurularım'dan takip edebilirsin.";

    Future<void> send(WidgetTester tester, String button) async {
      await tester.tap(find.text(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('basvurular-ekrani'), findsOneWidget);
      expect(find.text('Ödemen alındı, başvurun onaylandı.'), findsNothing);
      verifyNever(() => payment.pay(any()));
    }

    testWidgets('belge yüklenen ücretli kayıt: "Başvuruyu gönder", kart açılmaz, ödemenin sonra açılacağı yazar', (tester) async {
      final snapshot = cartSnapshot(kNow.add(const Duration(minutes: 5)), items: [kCartItem.copyWith(documentReview: true)]);
      when(() => repo.cart()).thenAnswer((_) async => Success(snapshot));
      stubCheckout(
        () async => const Success(
          CheckoutResult(orderId: 'o1', status: CheckoutStatus.paid, documentReview: true, paymentAfterReview: true),
        ),
      );
      await pumpCart(tester);
      expect(find.textContaining('Ödemeye geç'), findsNothing);
      expect(
        find.text("Belgelerin incelendikten sonra uygun bulunursa ödeme adımı açılır; ödemeyi Başvurularım'dan yaparsın."),
        findsOneWidget,
      );
      await send(tester, 'Başvuruyu gönder');
      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(find.text(later), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bellekte belge bilgisi yoksa da (uygulama yeniden açıldı) sonuç sunucunun yanıtından', (tester) async {
      stubCheckout(
        () async => const Success(CheckoutResult(orderId: 'o1', status: CheckoutStatus.paid, documentReview: true)),
      );
      await pumpCart(tester);
      await send(tester, 'Ödemeye geç · 20,00 ₺');
      expect(find.text(title), findsOneWidget);
      expect(find.text(later), findsNothing, reason: 'ücretsiz kayıtta ödeme satırı yok');
    });
  });

  testWidgets('ödemeye geçmeden geri → ayrılan yer bırakılır', (tester) async {
    await pumpCart(tester, fromPools: true);
    expect(find.text('Bayan Günlük Giriş'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('havuzlar-ekrani'), findsOneWidget);
    verify(() => repo.clear()).called(1);
  });

  testWidgets('ayrılmış yer yok → boş durum', (tester) async {
    when(() => repo.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow, items: const [])));
    await pumpCart(tester);
    expect(find.text('Ayrılmış bir yerin yok'), findsOneWidget);
  });
}
