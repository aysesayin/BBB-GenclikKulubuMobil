import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/athlete_dues.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/training_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view/dues_view.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view_model/dues_pay_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../events/discover_test_app.dart';
import 'training_fakes.dart';

/// Kart ekranının yerine geçer: isteği saklar, [result] döner.
class _Launcher implements PaymentLauncher {
  PaymentResult result = const PaymentResult(PaymentOutcome.success);
  final requests = <PaymentRequest>[];

  @override
  Future<PaymentResult> pay(PaymentRequest request) async {
    requests.add(request);
    return result;
  }
}

DuesMonth _m(String key, {DuesMonthStatus status = DuesMonthStatus.unpaid, bool payable = true, num amount = 600.1}) =>
    DuesMonth(key: key, amount: amount, status: status, payable: payable);

void main() {
  setUpAll(() async => initializeDateFormatting('tr'));

  group('ay seçimi (site utils/aidat.ts ile aynı)', () {
    final a = AthleteDues(
      id: 'spr-1',
      name: 'Ela',
      paymentOpen: true,
      months: [
        _m('2026-12-01'),
        _m('2026-09-01', status: DuesMonthStatus.paid),
        _m('2026-10-01', status: DuesMonthStatus.overdue),
        _m('2026-11-01'),
        _m('2027-01-01', payable: false),
      ],
    );

    test('ödenebilir aylar eskiden yeniye; en eski ay seçili başlar', () {
      final vm = DuesPayViewModel(a);
      expect(vm.months.map((m) => m.key), ['2026-10-01', '2026-11-01', '2026-12-01']);
      expect(vm.selected.map((m) => m.key), ['2026-10-01']);
      expect(vm.canPay, isFalse); // "kontrol ettim" işaretlenmeden ödenmez
    });

    test('ay atlanamaz: yeni ay eskileri de seçer, eski ayı bırakmak yenileri de bırakır; değişince onay sıfırlanır', () {
      final vm = DuesPayViewModel(a)..toggle(a.payableMonths[2], value: true);
      expect(vm.target.months, ['2026-10-01', '2026-11-01', '2026-12-01']);
      expect(vm.total, 1800.3);
      vm.confirm(value: true);
      expect(vm.canPay, isTrue);
      vm.toggle(a.payableMonths[1], value: false);
      expect(vm.target.months, ['2026-10-01']);
      expect(vm.confirmed, isFalse);
      vm
        ..toggle(a.payableMonths[0], value: false)
        ..confirm(value: true);
      expect(vm.selected, isEmpty);
      expect(vm.canPay, isFalse);
      vm.toggle(a.months[1], value: true); // ödenmiş ay seçimi değiştirmez
      expect(vm.selected, isEmpty);
    });
  });

  group('Aidatlarım › Öde', () {
    late FakeTrainingRepository repo;
    late _Launcher launcher;

    setUp(() {
      LoadableViewModel.clearMemo();
      repo = FakeTrainingRepository.sample();
      launcher = _Launcher();
      sl
        ..registerSingleton<TrainingRepository>(repo)
        ..registerSingleton<PaymentLauncher>(launcher);
    });
    tearDown(sl.reset);

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> openPay(WidgetTester tester, {bool dark = false, bool easy = false}) async {
      await pumpDiscoverScreen(tester, const DuesView(), size: const Size(360, 1700), dark: dark, easyMode: easy);
      await tester.tap(find.widgetWithText(AppButton, 'Öde'));
      await settle(tester);
    }

    Future<void> payBoth(WidgetTester tester) async {
      await tester.tap(find.text('Aralık 2026 · 600 ₺'));
      await tester.pump();
      await tester.tap(find.text('Sporcuyu, grubu ve seçilen ayları kontrol ettim'));
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Ödemeye geç'));
      await settle(tester);
    }

    for (final (name, dark, easy) in [('açık', false, false), ('koyu', true, false), ('kolay', false, true)]) {
      testWidgets('ay seçimi ekranı ($name): özet, aylar, toplam; onaylanınca kart ekranı özetle açılır', (tester) async {
        await openPay(tester, dark: dark, easy: easy);
        expect(find.text('Aidat öde'), findsOneWidget);
        expect(find.text('Çocuğun adına'), findsOneWidget);
        expect(find.text('Kasım 2026 · 600 ₺ · Gecikti'), findsOneWidget);
        expect(find.text('Seçilen 1 ay · 600,00 ₺'), findsOneWidget);
        await payBoth(tester);
        final r = launcher.requests.single;
        expect((r.dues?.athleteId, r.dues?.months.join(' '), r.amount), ('spr-ela', '2026-11-01 2026-12-01', 1200));
        expect((r.summary?.title, r.summary?.participant, r.summary?.months), ('Yüzme', 'Ela S. E.', 'Kasım 2026, Aralık 2026'));
        expect(find.text('Aidat ödemen alındı. Ela S. E. için seçilen aylar ödendi.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('yazı iki katıyken taşmaz', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpDiscoverScreen(tester, const DuesView(), size: const Size(360, 2600));
      await tester.tap(find.widgetWithText(AppButton, 'Öde'));
      await settle(tester);
      expect(find.text('Aidat öde'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sunucu "ödeme kapalı" derse neden yazar, "Öde" kalkar ve kapalı olduğu görünür', (tester) async {
      launcher.result = const PaymentResult(
        PaymentOutcome.failed,
        message: 'Online aidat ödemesi kapalı.',
        closed: true,
        code: 'aidat.odeme_kapali',
      );
      await openPay(tester);
      await payBoth(tester);
      expect(find.text('Ödeme tamamlanamadı'), findsOneWidget);
      expect(find.text('Online aidat ödemesi kapalı.'), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Öde'), findsNothing);
      expect(find.textContaining('Online aidat ödemesi şu an kapalı'), findsOneWidget);
    });

    testWidgets('vazgeçilirse ödeme açılmaz; ödeme sonrası aylar yeniden okunur', (tester) async {
      await openPay(tester);
      await tester.tap(find.bySemanticsLabel('Geri'));
      await settle(tester);
      expect(launcher.requests, isEmpty);
      await tester.tap(find.widgetWithText(AppButton, 'Öde'));
      await settle(tester);
      repo.athletes = Success([AthleteDues(id: 'spr-ela', name: 'Ela S. E.', branch: 'Yüzme', paymentOpen: true, months: [_m('2026-12-01', status: DuesMonthStatus.paid)])]);
      await payBoth(tester);
      expect(find.text('Ödenmemiş ay yok'), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Öde'), findsNothing);
    });
  });
}
