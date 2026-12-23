import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view_model/event_detail_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_apply_bar.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements EventRepository {}

/// `kayitEylemi` (ortak karar 0071; site `EventDetailPanel`): "Kaydol" / "Başvur", ücretliyse "· ücret", YOK → düğme yok.
void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  group('EventDetailViewModel', () {
    final now = DateTime(2026, 10, 16, 12);

    Future<EventDetailViewModel> load({RegistrationAction? action, String status = 'none'}) async {
      final repo = _MockRepo();
      final d = EventDetail(
        id: 'p1',
        title: 'Gençlik Kampı',
        categoryId: 'kamp',
        categoryLabel: 'Kamp',
        startsAt: DateTime(2026, 10, 24, 9),
        capacity: 50,
        attendeeCount: 10,
        applicationStatus: status,
        registration: action == null ? null : RegistrationStatus(code: RegistrationCode.open, action: action),
      );
      when(() => repo.detail('p1')).thenAnswer((_) async => Success(d));
      final vm = EventDetailViewModel(repo, 'p1', clock: () => now);
      await vm.load();
      return vm;
    }

    test('alan yok → Kaydol eylemi, düğme açık', () async {
      final vm = await load();
      expect((vm.cta, vm.action, vm.canApply), (EventCta.apply, RegistrationAction.register, true));
    });

    test('BASVUR → düğme açık, eylem başvuru', () async {
      final vm = await load(action: RegistrationAction.apply);
      expect((vm.cta, vm.action, vm.canApply), (EventCta.apply, RegistrationAction.apply, true));
    });

    test('YOK → kayıt düğmesi yok (davetli gibi), başvurulamaz', () async {
      final vm = await load(action: RegistrationAction.none);
      expect((vm.cta, vm.canApply), (EventCta.invited, false));
    });

    test('YOK olsa da önceki başvuru gösterilir', () async {
      final vm = await load(action: RegistrationAction.none, status: 'applied');
      expect(vm.cta, EventCta.applied);
    });
  });

  group('EventApplyBar', () {
    Future<void> pump(WidgetTester tester, EventApplyBar bar) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: bar),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    EventApplyBar bar({
      EventCta cta = EventCta.apply,
      RegistrationAction action = RegistrationAction.register,
      num price = 0,
      Widget? leading,
    }) => EventApplyBar(cta: cta, busy: false, onApply: () {}, onCalendar: () {}, action: action, price: price, leading: leading);

    testWidgets('ücretsiz: KAYDOL → "Kaydol", BASVUR → "Başvur"', (tester) async {
      await pump(tester, bar());
      expect(find.widgetWithText(AppButton, 'Kaydol'), findsOneWidget);
      await pump(tester, bar(action: RegistrationAction.apply));
      expect(find.widgetWithText(AppButton, 'Başvur'), findsOneWidget);
      expect(find.text('Kaydol'), findsNothing);
    });

    testWidgets('ücretli: "Kaydol · ücret" / "Başvur · ücret"; ücret solda yazıyorsa düğmede yok', (tester) async {
      await pump(tester, bar(price: 150));
      expect(find.textContaining(RegExp(r'^Kaydol · .*150')), findsOneWidget);
      await pump(tester, bar(price: 150, action: RegistrationAction.apply));
      expect(find.textContaining(RegExp(r'^Başvur · .*150')), findsOneWidget);
      await pump(tester, bar(price: 150, leading: const Text('Ücret')));
      expect(find.widgetWithText(AppButton, 'Kaydol'), findsOneWidget);
    });

    testWidgets('YOK (davetli CTA) → kayıt düğmesi yok', (tester) async {
      await pump(tester, bar(cta: EventCta.invited, action: RegistrationAction.none));
      expect(find.byType(AppButton), findsNothing);
      expect(find.textContaining('Kaydol'), findsNothing);
      expect(find.textContaining('Başvur'), findsNothing);
    });
  });
}
