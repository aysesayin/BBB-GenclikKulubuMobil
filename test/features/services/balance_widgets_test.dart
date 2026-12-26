import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view/cart_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view_model/cart_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/widgets/cart_sections.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view/payment_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view_model/payment_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'payment/payment_fakes.dart';
import 'svc_fixtures.dart';

/// "Bakiyemi kullan" (Satın al) ve kart ekranındaki bakiye dökümü; site `basvuru/[programId].vue` + `OdemeKartFormu`.
void main() {
  late MockCartRepository repo;

  // Gerçek yazı tipi: test yazı tipi çok daha geniş, taşma ölçümü yanıltırdı.
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
    registerPaymentFallback();
    final loader = FontLoader('Nunito');
    for (final w in [600, 700, 800, 900]) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
    }
    await loader.load();
  });

  void stub({num price = 100, num balance = 30}) {
    repo = MockCartRepository();
    final snapshot = cartSnapshot(kNow.add(const Duration(minutes: 5)), items: [kCartItem.copyWith(price: price)]);
    when(() => repo.cart()).thenAnswer((_) async => Success(snapshot));
    when(() => repo.discounts()).thenAnswer((_) async => const Success(<EligibleDiscount>[]));
    when(() => repo.coupons()).thenAnswer((_) async => Success(CouponWallet(balance: balance)));
    when(() => repo.clear()).thenAnswer((_) async => const Success<void>(null));
  }

  Future<void> pump(WidgetTester tester, Widget home, {Size size = const Size(393, 1200), double scale = 1, String language = 'tr'}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Widget cart() => CartView(
    createViewModel: () => CartViewModel(repo, payment: MockPaymentLauncher(), now: () => kNow, autoDiscounts: true),
  );

  testWidgets('kısmi bakiye: işaretli gelir, "Bakiyeden" satırı toplamı düşürür; kaldırılınca satır gider', (tester) async {
    stub();
    await pump(tester, cart());
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('Bakiyemi kullan'), findsOneWidget);
    expect(find.text('Bakiyen 30,00 ₺ · bu kayıtta 30,00 ₺ kullanılacak'), findsOneWidget);
    expect(find.text('Bakiyeden'), findsOneWidget);
    expect(find.text('−30,00 ₺'), findsOneWidget);
    expect(find.text('Ödemeye geç · 70,00 ₺'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('Bakiyen 30,00 ₺ · bu kayıtta kullanılmayacak'), findsOneWidget);
    expect(find.text('Bakiyeden'), findsNothing);
    expect(find.text('Ödemeye geç · 100,00 ₺'), findsOneWidget);
  });

  testWidgets('tam karşılayan bakiye: "Bakiyemle öde" ve not; kart markaları yok', (tester) async {
    stub(balance: 150);
    await pump(tester, cart());
    expect(find.text('Bakiyen 150,00 ₺ · bu kayıtta 100,00 ₺ kullanılacak'), findsOneWidget);
    expect(find.text('Bakiyemle öde'), findsOneWidget);
    expect(find.text('Tutarın tamamı bakiyenden karşılanır; kart bilgisi istenmez.'), findsOneWidget);
    expect(find.text('Sanal POS · 3D Secure ile güvenli ödeme'), findsNothing);
  });

  testWidgets('bakiye 0: kutu ve satır çizilmez', (tester) async {
    stub(balance: 0);
    await pump(tester, cart());
    expect(find.byType(BalanceToggle), findsNothing);
    expect(find.text('Bakiyeden'), findsNothing);
    expect(find.text('Ödemeye geç · 100,00 ₺'), findsOneWidget);
  });

  Widget card(PaymentRequest r) =>
      PaymentView(request: r, createViewModel: () => PaymentViewModel(FakePaymentRepository(), request: r, now: () => kNow));

  testWidgets('kart ekranı: hizmet bedeli = tutar + bakiye, "Bakiyeden −X", ödenecek; bakiye yoksa döküm yok', (tester) async {
    await pump(tester, card(const PaymentRequest(registrationId: 'k1', amount: 75, balanceDeduction: 25)));
    expect(find.text('Hizmet bedeli'), findsOneWidget);
    expect(find.text('100,00 ₺'), findsOneWidget);
    expect(find.text('Bakiyeden'), findsOneWidget);
    expect(find.text('−25,00 ₺'), findsOneWidget);
    expect(find.text('75,00 ₺'), findsOneWidget);
    expect(find.text('75,00 ₺ öde'), findsOneWidget);

    await pump(tester, const SizedBox());
    await pump(tester, card(const PaymentRequest(registrationId: 'k1', amount: 75)));
    expect(find.text('Hizmet bedeli'), findsNothing);
    expect(find.text('Bakiyeden'), findsNothing);
  });

  for (final language in ['tr', 'en']) {
    for (final balance in [1250.5, 99999]) {
      testWidgets('320 px, yazı 2.0, $language, bakiye $balance: Satın al taşmaz', (tester) async {
        stub(price: 12500.5, balance: balance);
        await pump(tester, cart(), size: const Size(320, 2400), scale: 2, language: language);
        expect(find.byType(BalanceToggle), findsOneWidget);
        final box = tester.getRect(find.byType(BalanceToggle));
        expect(box.left >= 0 && box.right <= 320, isTrue);
        for (final t in find.descendant(of: find.byType(BalanceToggle), matching: find.byType(UnbrokenText)).evaluate()) {
          expect(tester.getRect(find.byElementPredicate((e) => e == t)).right, lessThanOrEqualTo(box.right));
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('320 px, yazı 2.0, $language: kart ekranının dökümü taşmaz', (tester) async {
      const r = PaymentRequest(registrationId: 'k1', amount: 12500.5, balanceDeduction: 1250.5, title: 'Yetişkin Yüzme Kursu');
      await pump(tester, card(r), size: const Size(320, 2400), scale: 2, language: language);
      final l = lookupAppLocalizations(Locale(language));
      expect(tester.getRect(find.text(l.svcCardServiceFee)).right, lessThanOrEqualTo(320));
      expect(tester.getRect(find.textContaining('1.250,50')).right, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);
    });
  }
}
