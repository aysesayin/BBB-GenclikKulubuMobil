import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_item.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view/event_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view_model/event_detail_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_apply_bar.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'discover_test_app.dart';

class _MockRepo extends Mock implements EventRepository {}

const _note = 'Bu program yalnız belediye ve bağlı kuruluş personeline açık.';

/// Personele özel program (ortak karar 0078, mobil-program-kayit §7): "Personele özel" etiketi, hedef kitlede olmayana
/// kayıt düğmesi yerine açıklama, görünmeyen programın ayrıntısında "Program bulunamadı".
void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  final now = DateTime(2026, 10, 16, 12);

  EventDetail detail({bool staff = true}) => EventDetail(
    id: 'p1',
    title: 'Personel Yogası',
    categoryId: 'spor',
    categoryLabel: 'Spor',
    startsAt: DateTime(2026, 10, 24, 9),
    capacity: 20,
    registration: RegistrationStatus(code: RegistrationCode.open, staffOnly: staff),
  );

  ProgramConditions conditions(ConditionStatus status) => ProgramConditions(
    items: [ConditionItem(id: 'k1', type: ConditionItem.audienceType, required: true, status: status)],
  );

  group('EventDetailViewModel', () {
    Future<(EventDetailViewModel, List<String>)> load({bool staff = true, ApiResult<ProgramConditions>? answer}) async {
      final repo = _MockRepo();
      when(() => repo.detail('p1')).thenAnswer((_) async => Success(detail(staff: staff)));
      final asked = <String>[];
      final vm = EventDetailViewModel(
        repo,
        'p1',
        clock: () => now,
        audience: answer == null
            ? null
            : (id) {
                asked.add(id);
                return Future.value(answer);
              },
      );
      await vm.load();
      return (vm, asked);
    }

    test('HEDEF_KITLE EKSIK → düğme yerine açıklama (staffOnly), başvurulamaz', () async {
      final (vm, asked) = await load(answer: Success(conditions(ConditionStatus.missing)));
      expect(asked, ['p1']);
      expect((vm.cta, vm.canApply, vm.outsideAudience), (EventCta.staffOnly, false, true));
    });

    test('HEDEF_KITLE SAGLANIYOR → kayıt düğmesi açık', () async {
      final (vm, _) = await load(answer: Success(conditions(ConditionStatus.met)));
      expect((vm.cta, vm.canApply), (EventCta.apply, true));
    });

    test('şartlar alınamazsa engellenmez (yer tutmada sunucu yine denetler)', () async {
      final (vm, _) = await load(answer: const Failure(NetworkException()));
      expect(vm.cta, EventCta.apply);
    });

    test('personele özel olmayan programda şartlar sorulmaz', () async {
      final (vm, asked) = await load(staff: false, answer: Success(conditions(ConditionStatus.missing)));
      expect(asked, isEmpty);
      expect(vm.cta, EventCta.apply);
    });

    test('misafirde ya da çocukta denetim yok (audience null): düğme kalır, giriş isteyen akış sürer', () async {
      final repo = _MockRepo();
      when(() => repo.detail('p1')).thenAnswer((_) async => Success(detail()));
      final vm = EventDetailViewModel(repo, 'p1', clock: () => now, audience: (_) => null);
      await vm.load();
      expect(vm.cta, EventCta.apply);
    });
  });

  group('widget', () {
    Widget app(Widget child) => MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: child),
    );

    testWidgets('EventApplyBar staffOnly → açıklama, kayıt düğmesi yok', (tester) async {
      await tester.pumpWidget(app(EventApplyBar(cta: EventCta.staffOnly, busy: false, onApply: () {}, onCalendar: () {})));
      await tester.pump();
      expect(find.text(_note), findsOneWidget);
      expect(find.byType(AppButton), findsNothing);
      expect(find.text('Kaydol'), findsNothing);
    });

    testWidgets('kartta "Personele özel" etiketi yalnız personel programında', (tester) async {
      EventItem item({required bool staff}) => EventItem(
        id: 'p1',
        title: 'Personel Yogası',
        categoryId: 'spor',
        categoryLabel: 'Spor',
        startsAt: DateTime(2026, 10, 24, 9),
        registration: RegistrationStatus(code: RegistrationCode.open, staffOnly: staff),
      );
      await tester.pumpWidget(app(SingleChildScrollView(child: EventCard(event: item(staff: true), onTap: () {}))));
      await tester.pump();
      expect(find.text('Personele özel'), findsOneWidget);
      await tester.pumpWidget(app(SingleChildScrollView(child: EventCard(event: item(staff: false), onTap: () {}))));
      await tester.pump();
      expect(find.text('Personele özel'), findsNothing);
    });
  });

  group('ayrıntı 404', () {
    late _MockRepo repo;

    setUp(() {
      repo = _MockRepo();
      sl.registerSingleton<EventRepository>(repo);
    });

    tearDown(() => sl.reset());

    testWidgets('görünmeyen / olmayan program → "Program bulunamadı"; personele özel olduğu söylenmez', (tester) async {
      when(() => repo.detail('p-gizli')).thenAnswer(
        (_) async => const Failure(NotFoundException(serverMessage: 'Program bulunamadı.', code: 'program.bulunamadi')),
      );
      await pumpDiscoverScreen(tester, const EventDetailView(id: 'p-gizli'));
      expect(find.text('Program bulunamadı'), findsOneWidget);
      expect(find.text('Bağlantı eski olabilir ya da program artık yayında değil.'), findsOneWidget);
      expect(find.textContaining('personel'), findsNothing);
      expect(find.text('Tekrar dene'), findsNothing);
      // Kayıt çubuğu yok.
      expect(find.byType(EventApplyBar), findsNothing);
    });
  });
}
