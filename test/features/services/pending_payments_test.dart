import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/pending_payment/view_model/pending_payments_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/pending_payment/widgets/pending_payment_sheet.dart';
import 'package:bbb_genclik_kulubu_app/features/services/pending_payment/widgets/pending_payment_strip.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

void main() {
  late MockApplicationRepository repo;
  late MockPaymentLauncher payment;
  late FakeClock clock;
  late ValueNotifier<bool> signedIn;

  Application pending(String id, Duration left, {String title = 'Yüzme Kursu · 7–9 yaş'}) =>
      Application(id: id, title: title, status: ApplicationStatus.pendingPayment, paymentDueAt: kNow.add(left));

  PendingPaymentsViewModel build() => PendingPaymentsViewModel(
    repo,
    payment: payment,
    session: signedIn,
    signedIn: () => signedIn.value,
    now: clock.call,
    ticking: false,
  );

  void serve(List<Application> apps) => when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success(apps));

  void serveOffers(List<WaitlistOffer> offers) => when(() => repo.offers()).thenAnswer((_) async => Success(offers));

  WaitlistOffer offer(String id, Duration left, {String title = 'Tenis Okulu · 10–12 yaş'}) =>
      WaitlistOffer(id: id, applicationId: 'k-$id', title: title, place: 'Atatürk Spor Salonu', deadline: kNow.add(left));

  setUpAll(registerPaymentFallback);

  setUp(() {
    repo = MockApplicationRepository();
    payment = MockPaymentLauncher();
    clock = FakeClock(kNow);
    signedIn = ValueNotifier(true);
    serveOffers(const []);
  });

  group('PendingPaymentsViewModel', () {
    test('yalnız süresi süren ödeme bekleyenler, bitişi en yakın önce', () async {
      serve([
        const Application(id: 'ok', title: 'Onaylı', status: ApplicationStatus.approved, paid: true),
        pending('late', const Duration(minutes: 14)),
        pending('gone', const Duration(minutes: -1)),
        const Application(id: 'nodue', title: 'Süresiz', status: ApplicationStatus.pendingPayment),
        pending('soon', const Duration(minutes: 3)),
      ]);
      final vm = build()..start();
      await vm.refresh(force: true);

      expect(vm.tasks.map((t) => t.application!.id), ['soon', 'late']);
      expect(vm.first?.application?.id, 'soon');
      expect(vm.count, 2);
      verify(() => repo.list(status: 'active')).called(greaterThanOrEqualTo(1));
    });

    test('son 2 dakikada acil; süre dolunca şeritten düşer', () async {
      serve([pending('a', const Duration(minutes: 2, seconds: 30))]);
      final vm = build()..start();
      await vm.refresh(force: true);
      final a = vm.first!;
      expect(vm.isUrgent(a), isFalse);

      clock.advance(const Duration(seconds: 31));
      expect(vm.isUrgent(a), isTrue);
      expect(vm.remaining(a), const Duration(minutes: 1, seconds: 59));

      clock.advance(const Duration(minutes: 2));
      vm.tick();
      expect(vm.first, isNull);
      expect(vm.remaining(a), Duration.zero);
    });

    test('süre çizgisi: 15 dk ya da ilk görülen kalan süre, hangisi uzunsa', () async {
      serve([pending('short', const Duration(minutes: 12, seconds: 34)), pending('long', const Duration(minutes: 40))]);
      final vm = build()..start();
      await vm.refresh(force: true);
      final short = vm.tasks.first, long = vm.tasks.last;

      expect(vm.progress(short), closeTo(754 / 900, .001));
      expect(vm.progress(long), 1);

      clock.advance(const Duration(minutes: 20));
      expect(vm.progress(long), closeTo(.5, .001));
    });

    test('misafirken istek yok; giriş yapınca yüklenir, çıkınca temizlenir', () async {
      signedIn.value = false;
      serve([pending('a', const Duration(minutes: 10))]);
      final vm = build()..start();
      await Future<void>.delayed(Duration.zero);
      verifyNever(() => repo.list(status: any(named: 'status')));
      expect(vm.first, isNull);

      signedIn.value = true;
      await Future<void>.delayed(Duration.zero);
      expect(vm.first?.application?.id, 'a');

      signedIn.value = false;
      expect(vm.first, isNull);
    });

    test('sayfa değişiminde 30 sn sınırı; ödeme / başvuru akışından dönüşte hemen', () async {
      serve([pending('a', const Duration(minutes: 10))]);
      final vm = build()..start();
      await vm.refresh(force: true);
      clearInteractions(repo);

      vm.onLocation('/kesfet', '/firsatlar');
      await Future<void>.delayed(Duration.zero);
      verifyNever(() => repo.list(status: any(named: 'status')));

      vm.onLocation('/odeme', '/kesfet');
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.list(status: any(named: 'status'))).called(1);

      clock.advance(PendingPaymentsViewModel.refreshInterval);
      vm.onLocation('/kesfet', '/buan');
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.list(status: any(named: 'status'))).called(1);
    });

    test('Öde: Başvurularım ile aynı ödeme akışı, sonra liste yenilenir', () async {
      serve([pending('a', const Duration(minutes: 10))]);
      when(() => repo.pay('a')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'a', amount: 450, status: CheckoutStatus.pending3ds)));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.success));
      final vm = build()..start();
      await vm.refresh(force: true);
      serve(const []);

      final attempt = await vm.pay(vm.first!.application!);

      expect(attempt?.kind, PaymentOutcome.success);
      expect(vm.first, isNull);
      expect(vm.isPaying('a'), isFalse);
    });

    test('yer teklifleri de şeritte: ödemelerle birlikte bitişi en yakın önce; süresi geçen yok', () async {
      serve([pending('p', const Duration(minutes: 12))]);
      serveOffers([offer('t1', const Duration(hours: 5)), offer('t0', const Duration(minutes: 6)), offer('eski', const Duration(minutes: -1))]);
      final vm = build()..start();
      await vm.refresh(force: true);

      expect(vm.tasks.map((t) => t.key), ['teklif:t0', 'odeme:p', 'teklif:t1']);
      expect(vm.onlyPayments, isFalse);
      expect(vm.task('teklif:t1')?.title, 'Tenis Okulu · 10–12 yaş');
      expect(vm.task('teklif:eski'), isNull);
    });

    test('teklif son 2 dakikada kırmızıya dönmez; süre çizgisi ilk görülen kalan süreden', () async {
      serve(const []);
      serveOffers([offer('t', const Duration(hours: 4))]);
      final vm = build()..start();
      await vm.refresh(force: true);
      final t = vm.first!;
      expect(t.isPayment, isFalse);
      expect(vm.progress(t), 1);

      clock.advance(const Duration(hours: 2));
      expect(vm.progress(t), closeTo(.5, .001));

      clock.advance(const Duration(hours: 1, minutes: 59));
      expect(vm.isUrgent(t), isFalse);
    });

    test('teklifler okunamazsa ödemeler yine görünür', () async {
      serve([pending('p', const Duration(minutes: 12))]);
      when(() => repo.offers()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = build()..start();
      await vm.refresh(force: true);
      expect(vm.tasks.map((t) => t.key), ['odeme:p']);
    });

    test('Başvurularım\'da şerit yok', () {
      expect(PendingPaymentsViewModel.hiddenOn('/profil/basvurularim'), isTrue);
      expect(PendingPaymentsViewModel.hiddenOn('/profil/basvurularim/k1'), isTrue);
      expect(PendingPaymentsViewModel.hiddenOn('/kesfet'), isFalse);
      expect(PendingPaymentsViewModel.hiddenOn(null), isFalse);
    });

    test('kalan süre biçimi', () {
      expect(formatPendingCountdown(const Duration(minutes: 12, seconds: 34)), '12:34');
      expect(formatPendingCountdown(const Duration(seconds: 108)), '1:48');
      expect(formatPendingCountdown(const Duration(hours: 3, minutes: 5, seconds: 9)), '3:05:09');
      expect(formatPendingCountdown(const Duration(seconds: -5)), '0:00');
    });
  });

  group('PendingPaymentStrip', () {
    Future<PendingPaymentsViewModel> pump(
      WidgetTester tester,
      List<Application> apps, {
      ThemeData? theme,
      List<WaitlistOffer> offers = const [],
      VoidCallback? onList,
    }) async {
      serve(apps);
      serveOffers(offers);
      final vm = build()..start();
      await tester.runAsync(() => vm.refresh(force: true));
      await tester.pumpWidget(
        MaterialApp(
          theme: theme ?? AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(width: 390, child: PendingPaymentStrip(vm: vm, onPay: () {}, onOpen: () {}, onList: onList ?? () {})),
            ),
          ),
        ),
      );
      return vm;
    }

    testWidgets('tek kayıt: etiket, kalan süre, ad ve Öde', (tester) async {
      await pump(tester, [pending('a', const Duration(minutes: 12, seconds: 34))]);
      expect(find.textContaining('ÖDEME BEKLİYOR'), findsOneWidget);
      expect(find.textContaining('12:34 kaldı'), findsOneWidget);
      expect(find.text('Yüzme Kursu · 7–9 yaş'), findsOneWidget);
      expect(find.text('Öde'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('son 2 dakika: SÜRE DOLUYOR', (tester) async {
      await pump(tester, [pending('a', const Duration(minutes: 1, seconds: 48))]);
      expect(find.textContaining('SÜRE DOLUYOR'), findsOneWidget);
      expect(find.textContaining('1:48 kaldı'), findsOneWidget);
    });

    testWidgets('birden çok kayıt: sayı, "ve 1 başvuru daha" ve Gör; koyu temada taşma yok', (tester) async {
      await pump(tester, [
        pending('a', const Duration(minutes: 12, seconds: 34)),
        pending('b', const Duration(minutes: 14), title: 'Tenis Okulu · 10–12 yaş'),
      ], theme: AppTheme.dark);
      expect(find.textContaining('2 ÖDEME BEKLİYOR'), findsOneWidget);
      expect(find.text('Yüzme Kursu · 7–9 yaş ve 1 başvuru daha'), findsOneWidget);
      expect(find.text('Gör'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ayrıntı penceresi: süre, açıklama, Ödemeye geç; kayıt düşünce kapanır', (tester) async {
      final vm = await pump(tester, [pending('a', const Duration(minutes: 12, seconds: 34))]);
      var paid = 0;
      final context = tester.element(find.byType(PendingPaymentStrip));
      PendingPaymentSheet.show(context, vm: vm, app: vm.first!.application!, onPay: () => paid++, onList: () {});
      await tester.pumpAndSettle();

      expect(find.text('YERİN AYRILDI'), findsOneWidget);
      expect(find.text('12:34'), findsOneWidget);
      expect(tester.getTopLeft(find.text('kaldı')).dx - tester.getTopRight(find.text('12:34')).dx, lessThan(16));
      expect(find.textContaining('Süre dolmadan ödersen'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Ödemeye geç'));
      await tester.pumpAndSettle();
      expect(paid, 1);
      expect(find.text('YERİN AYRILDI'), findsNothing);

      PendingPaymentSheet.show(context, vm: vm, app: vm.first!.application!, onPay: () {}, onList: () {});
      await tester.pumpAndSettle();
      clock.advance(const Duration(minutes: 13));
      vm.tick();
      await tester.pumpAndSettle();
      expect(find.text('YERİN AYRILDI'), findsNothing);
    });

    testWidgets('yer teklifi: YER AÇILDI, saat/dakika, Yanıtla → Başvurularım', (tester) async {
      var listed = 0;
      await pump(tester, const [], offers: [offer('t', const Duration(hours: 5, minutes: 12))], onList: () => listed++);
      expect(find.textContaining('YER AÇILDI'), findsOneWidget);
      expect(find.textContaining('5 sa 12 dk kaldı'), findsOneWidget);
      expect(find.text('Tenis Okulu · 10–12 yaş'), findsOneWidget);
      expect(find.text('Öde'), findsNothing);

      await tester.tap(find.text('Yanıtla'));
      await tester.tap(find.text('Tenis Okulu · 10–12 yaş'));
      expect(listed, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ödeme ve teklif birlikte: SÜRELİ İŞİN VAR ve Gör', (tester) async {
      await pump(tester, [pending('p', const Duration(minutes: 12, seconds: 34))], offers: [offer('t', const Duration(minutes: 40))]);
      expect(find.textContaining('2 SÜRELİ İŞİN VAR'), findsOneWidget);
      expect(find.textContaining('12:34 kaldı'), findsOneWidget);
      expect(find.text('Yüzme Kursu · 7–9 yaş ve 1 başvuru daha'), findsOneWidget);
      expect(find.text('Gör'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('kayıt yoksa şerit çizilmez', (tester) async {
      await pump(tester, const []);
      expect(find.text('Öde'), findsNothing);
      expect(find.byType(InkWell), findsNothing);
    });
  });
}
