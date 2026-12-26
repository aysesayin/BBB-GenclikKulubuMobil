// Program sayfasında seçim (site `ProgramSatinAlma`): kimin için, seans, indirimli ücret özeti ve "Kaydol".
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/catalog/catalog.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/catalog_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view/event_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_apply_bar.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/apply_models.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/widgets/apply_form_rows.dart';
import 'package:bbb_genclik_kulubu_app/features/services/selection/widgets/program_selection_section.dart';
import 'package:bbb_genclik_kulubu_app/features/services/session/widgets/session_day_pager.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../services/svc_fixtures.dart';
import 'discover_test_app.dart';
import 'selection_test_deps.dart';

class _MockEvents extends Mock implements EventRepository {}

class _MockCatalog extends Mock implements CatalogRepository {}

const _groups = [
  ApplicationGroup(id: 'g1', name: 'A', days: [2, 4], start: '17:00', end: '18:30', left: 3),
  ApplicationGroup(id: 'g2', name: 'B', days: [6], start: '10:00', end: '11:30', left: 5),
];

const _discount = DiscountPreview(
  listPrice: 1000,
  totalDiscount: 300,
  finalPrice: 700,
  lines: [
    DiscountLine(code: DiscountLine.staffCode, amount: 200),
    DiscountLine(code: DiscountLine.siblingCode, name: 'Kardeş', amount: 100),
  ],
);

void main() {
  late _MockEvents events;
  Object? pushed;

  setUpAll(() async {
    registerFallbackValue(DateTime(2026));
    await initializeDateFormatting('tr');
    // Gerçek yazı tipi: test yazı tipi çok daha geniş, taşma ölçümü yanıltırdı.
    final loader = FontLoader('Nunito');
    for (final w in [600, 700, 800, 900]) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
    }
    await loader.load();
  });

  setUp(() {
    pushed = null;
    events = _MockEvents();
    final catalog = _MockCatalog();
    when(() => catalog.lessons(any())).thenAnswer((_) async => const Success(<ProgramLesson>[]));
    sl
      ..registerSingleton<EventRepository>(events)
      ..registerSingleton<CatalogRepository>(catalog);
  });

  tearDown(sl.reset);

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    double scale = 1,
    String language = 'tr',
    bool sessionSale = false,
    num price = 1000,
  }) async {
    final start = DateTime.now().add(const Duration(days: 30));
    when(() => events.detail(any())).thenAnswer(
      (_) async => Success(
        EventDetail(
          id: 'p1',
          title: 'Yüzme Kursu',
          categoryId: 'spor',
          categoryLabel: 'Spor',
          startsAt: start,
          endsAt: start.add(const Duration(days: 60)),
          price: price,
          sessionSale: sessionSale,
        ),
      ),
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const EventDetailView(id: 'p1')),
        GoRoute(
          path: Routes.apply('p1'),
          builder: (_, s) {
            pushed = s.extra;
            return const Scaffold(body: Text('basvuru-ekrani'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    final prefs = await testUiPrefs();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UiPrefsController>.value(value: prefs),
          ChangeNotifierProvider<SessionController>.value(value: sl<SessionController>()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          routerConfig: router,
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Finder bar(String text) => find.descendant(of: find.byType(EventApplyBar), matching: find.text(text));

  /// Ekranın ortasına getirir (üstte sabit başlık, altta çubuk var).
  Future<void> show(WidgetTester tester, Finder f) async {
    await Scrollable.ensureVisible(tester.element(f), alignment: .5);
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('seans seçilmeden "Kaydol" seçim yerini gösterir; seçilince kişi ve seans başvuruya taşınır', (tester) async {
    registerSelectionDeps(program: const ProgramApplication(programId: 'p1', groups: _groups, participants: [kSelf, kChild]));
    await pump(tester);
    expect(find.text('KİMİN İÇİN?'), findsOneWidget);
    expect(find.text('SEANS'), findsOneWidget);
    await tester.tap(bar('Kaydol'));
    await settle(tester);
    expect(pushed, isNull);
    expect(find.text('Bir seans seçmen gerekiyor.'), findsOneWidget);
    expect(tester.getTopLeft(find.text('SEANS')).dy, inInclusiveRange(110, 400), reason: 'sabit başlığın altında kalmaz');

    await show(tester, find.text('Deniz'));
    await tester.tap(find.text('Deniz'));
    await settle(tester);
    await show(tester, find.byKey(const ValueKey('group-g2')));
    await tester.tap(find.byKey(const ValueKey('group-g2')));
    await settle(tester);
    expect(find.text('Bir seans seçmen gerekiyor.'), findsNothing);
    await tester.tap(bar('Kaydol'));
    await settle(tester);
    expect(find.text('basvuru-ekrani'), findsOneWidget);
    final args = pushed! as ApplicationFormArgs;
    expect((args.participantId, args.groupId, args.price), ('chd-deniz', 'g2', 1000));
  });

  testWidgets('personel ve kardeş indirimi: eski fiyat, indirimli fiyat, adları ve yüzdeleri', (tester) async {
    final deps = registerSelectionDeps();
    when(
      () => deps.cart.discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')),
    ).thenAnswer((_) async => const Success(_discount));
    await pump(tester);
    expect(find.text('SEÇİMİN'), findsOneWidget);
    expect(find.text('Personel indirimi %20 + Kardeş indirimi %10'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('İndirimsiz ücret: .*1.000.*İndirimli ücret: .*700.*Personel indirimi %20')),
      findsOneWidget,
    );
    expect(find.descendant(of: find.byType(EventApplyBar), matching: find.textContaining('700')), findsOneWidget);
  });

  testWidgets('yaşı uymayan kişi: neden yazar, "Kaydol" pasif; çocuğa geçince açılır', (tester) async {
    registerSelectionDeps(program: const ProgramApplication(programId: 'p1', minAge: 6, maxAge: 12, participants: [kSelf, kChild]));
    await pump(tester);
    AppButton button() => tester.widget<AppButton>(find.descendant(of: find.byType(EventApplyBar), matching: find.byType(AppButton)));
    expect(find.text('Ayşe Su bu programa kayıt olamaz.'), findsOneWidget);
    expect(find.text('Bu program 6–12 yaş içindir; seçtiğin kişi bu aralıkta değil.'), findsOneWidget);
    expect(button().onPressed, isNull);
    await show(tester, find.text('Deniz'));
    await tester.tap(find.text('Deniz'));
    await settle(tester);
    expect(find.text('Ayşe Su bu programa kayıt olamaz.'), findsNothing);
    expect(button().onPressed, isNotNull);
  });

  testWidgets('misafir: kişi sorulmaz, gruplar görünür, "Kaydol" açık', (tester) async {
    registerSelectionDeps(
      signedIn: false,
      program: const ProgramApplication(programId: 'p1', groups: _groups, participants: [kSelf]),
    );
    await pump(tester);
    expect(find.text('Üye olunca adın gelir'), findsOneWidget);
    expect(find.text('Ayşe Su'), findsNothing);
    expect(find.byType(ApplyGroupRow), findsNWidgets(2));
    expect(find.text('Çocuk ekle'), findsNothing);
  });

  testWidgets('seansla satılan program: gün ve saat sayfada seçilir', (tester) async {
    final deps = registerSelectionDeps(
      program: const ProgramApplication(programId: 'p1', sessionSale: true, participants: [kSelf, kChild]),
    );
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    // Haftanın son günü geç saatte: testin çalıştığı ana göre hep gelecekte.
    final at = DateTime(monday.year, monday.month, monday.day + 6, 23, 58);
    when(() => deps.facility.sessions(any(), from: any(named: 'from'), to: any(named: 'to'))).thenAnswer(
      (_) async => Success(
        sessionWeek(
          swim: false,
          days: [for (var i = 0; i < 7; i++) sessionDay(DateTime(monday.year, monday.month, monday.day + i))],
          slots: [slot('s1', at)],
        ),
      ),
    );
    await pump(tester, sessionSale: true, price: 100);
    expect(find.byType(ProgramSessionPicker), findsOneWidget);
    expect(find.text('Günlük girişler'), findsOneWidget);
    expect(find.text('Bir tarih ve giriş saati seç'), findsOneWidget);
    await show(tester, find.byType(SessionSlotRow));
    await tester.tap(find.byType(SessionSlotRow));
    await settle(tester);
    expect(find.text('Bir tarih ve giriş saati seç'), findsNothing);
    await tester.tap(find.descendant(of: find.byType(EventApplyBar), matching: find.byType(AppButton)));
    await settle(tester);
    final args = pushed! as ApplicationFormArgs;
    expect((args.source, args.sessionId, args.participantId), (ApplySource.session, 's1', 'usr-demo'));
    // Takvim yoklaması ekranla birlikte dursun.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final language in ['tr', 'en']) {
    testWidgets('320 px, 2.0 yazı ölçeği ($language): kişi, seans, özet ve düğme taşmaz', (tester) async {
      final deps = registerSelectionDeps(
        program: const ProgramApplication(programId: 'p1', groups: _groups, participants: [kSelf, kChild], left: 8),
      );
      when(
        () => deps.cart.discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')),
      ).thenAnswer((_) async => const Success(_discount));
      await pump(tester, size: const Size(320, 900), scale: 2, language: language);
      expect(find.byType(ProgramSelectionSection), findsOneWidget);
      expect(find.byType(ProgramSelectionSummary), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final row in find.byType(ApplyGroupRow).evaluate()) {
        expect(row.size!.height, greaterThanOrEqualTo(44));
      }
    });
  }
}
