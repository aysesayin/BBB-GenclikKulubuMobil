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
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/catalog_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view/event_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_apply_bar.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/apply_models.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/widgets/apply_form_rows.dart';
import 'package:bbb_genclik_kulubu_app/features/services/selection/widgets/program_selection_section.dart';
import 'package:bbb_genclik_kulubu_app/features/services/selection/widgets/session_day_picker.dart';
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
    bool ended = false,
  }) async {
    // Seansla satılan program bugün başlar: takvim bugünden ileri gösterir. [ended]: dün bitti.
    final now = DateTime.now();
    final start = ended
        ? now.subtract(const Duration(days: 30))
        : (sessionSale ? now : now.add(const Duration(days: 30)));
    when(() => events.detail(any())).thenAnswer(
      (_) async => Success(
        EventDetail(
          id: 'p1',
          title: 'Yüzme Kursu',
          categoryId: 'spor',
          categoryLabel: 'Spor',
          startsAt: start,
          endsAt: ended ? now.subtract(const Duration(days: 1)) : start.add(const Duration(days: 60)),
          // Canlıdaki kort gibi: programın son günü geçti ama kayıt açık görünüyor.
          registration: ended ? const RegistrationStatus(code: RegistrationCode.open) : null,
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

  /// Takvimdeki saat satırı. Programın kendi başlangıç saati de (test çalışırken "şimdi") aynı metni taşıyabilir:
  /// test 23:30'da çalışınca düz metin araması iki öğe buluyordu.
  Finder hourRow(String text) => find.descendant(of: find.byType(SessionDayPicker), matching: find.textContaining(text));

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

  /// Yarın (testin çalıştığı saate bakmadan hep gelecekte).
  DateTime tomorrow([int hour = 0, int minute = 0]) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 1, hour, minute);
  }

  /// Seansla satılan program: şeridin günleri (bugünden 7 gün), yarın 23:58'de tek seans ve istenirse başkaları.
  void stubSessions(MockFacilityRepository facility, {List<SessionSlot> extra = const []}) {
    final now = DateTime.now();
    when(() => facility.sessions(any(), from: any(named: 'from'), to: any(named: 'to'))).thenAnswer(
      (_) async => Success(
        sessionWeek(
          swim: false,
          days: [for (var i = 0; i <= 7; i++) sessionDay(DateTime(now.year, now.month, now.day + i))],
          slots: [slot('s1', tomorrow(23, 58)), ...extra],
        ),
      ),
    );
  }

  testWidgets('seansla satılan program: takvimden gün, listeden saat seçilir, alt çubukta özetlenir', (tester) async {
    final deps = registerSelectionDeps(
      program: const ProgramApplication(programId: 'p1', sessionSale: true, participants: [kSelf, kChild]),
    );
    stubSessions(deps.facility);
    await pump(tester, sessionSale: true, price: 100);
    expect(find.byType(ProgramSessionPicker), findsOneWidget);
    expect(find.text('Gün ve saat seç'), findsOneWidget);
    expect(find.textContaining('Her seans 1 saat'), findsOneWidget);
    // Eski "Günlük girişler" listesi, haftalık tablo ve "SEÇİMİN" kutusu yok.
    expect(find.text('Günlük girişler'), findsNothing);
    expect(find.byType(SessionSlotRow), findsNothing);
    expect(find.byType(ProgramSelectionSummary), findsNothing);
    expect(bar('Saat seçmedin'), findsOneWidget);
    expect(bar('Saat seç'), findsOneWidget);

    // Saat seçmeden düğme: eksik notu, başvuru açılmaz.
    await tester.tap(find.descendant(of: find.byType(EventApplyBar), matching: find.byType(AppButton)));
    await settle(tester);
    expect(find.text('Önce bir saat seç.'), findsOneWidget);
    expect(pushed, isNull);

    // Takvimde boş saati olan gün (yarın) seçili açılır; saat satırı "23:58–00:58".
    expect(find.text('Boş var'), findsOneWidget);
    final hour = hourRow('23:58–');
    await show(tester, hour);
    await tester.tap(hour);
    await settle(tester);
    expect(find.text('Önce bir saat seç.'), findsNothing);
    expect(find.text('Seçildi'), findsOneWidget);
    expect(bar('Devam et'), findsOneWidget);
    expect(find.descendant(of: find.byType(EventApplyBar), matching: find.textContaining('23:58')), findsOneWidget);
    expect(find.byType(SessionDayPicker), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(EventApplyBar), matching: find.byType(AppButton)));
    await settle(tester);
    final args = pushed! as ApplicationFormArgs;
    expect((args.source, args.sessionId, args.participantId), (ApplySource.session, 's1', 'usr-demo'));
    // Takvim yoklaması ekranla birlikte dursun.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('seansla satılan program: dolu saat üstü çizili "Dolu", seçilemez', (tester) async {
    final deps = registerSelectionDeps(
      program: const ProgramApplication(programId: 'p1', sessionSale: true, participants: [kSelf, kChild]),
    );
    stubSessions(deps.facility, extra: [slot('s-dolu', tomorrow(23, 30), booked: 60)]);
    await pump(tester, sessionSale: true, price: 100);
    final full = hourRow('23:30–');
    await show(tester, full);
    expect(find.descendant(of: find.byType(SessionDayPicker), matching: find.text('Dolu')), findsWidgets);
    await tester.tap(full);
    await settle(tester);
    expect(bar('Saat seçmedin'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('seansla satılan program: Bay / Bayan seansı satırda yazar; ücretler farklıysa "Her seans" satırı yok', (tester) async {
    final deps = registerSelectionDeps(
      program: const ProgramApplication(programId: 'p1', sessionSale: true, participants: [kSelf, kChild]),
    );
    stubSessions(
      deps.facility,
      extra: [
        slot('bay', tomorrow(10), gender: Gender.male),
        slot('bayan', tomorrow(11), gender: Gender.female).copyWith(price: 150),
      ],
    );
    await pump(tester, sessionSale: true, price: 100);
    await show(tester, find.byType(SessionDayPicker));
    // Ücretler farklı: her satırda fiyat da yazar.
    expect(find.text('Bay · 100 ₺'), findsOneWidget);
    expect(find.text('Bayan · 150 ₺'), findsOneWidget);
    expect(find.textContaining('Her seans'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final signedIn in [true, false]) {
    testWidgets('seansla satılan program bitti (${signedIn ? 'üye' : 'misafir'}): gün yok notu, düğme pasif', (tester) async {
      final deps = registerSelectionDeps(
        signedIn: signedIn,
        program: const ProgramApplication(programId: 'p1', sessionSale: true, participants: [kSelf, kChild]),
      );
      await pump(tester, sessionSale: true, price: 100, ended: true);
      expect(find.text('Şu an seçilebilecek gün yok'), findsOneWidget);
      final button = tester.widget<AppButton>(find.descendant(of: find.byType(EventApplyBar), matching: find.byType(AppButton)));
      expect(button.onPressed, isNull);
      // Bitmiş aralık için takvim istenmez.
      verifyNever(() => deps.facility.sessions(any(), from: any(named: 'from'), to: any(named: 'to')));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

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

    testWidgets('320 px, 2.0 yazı ölçeği ($language): takvim, saatler ve alt çubuk taşmaz', (tester) async {
      final deps = registerSelectionDeps(
        program: const ProgramApplication(programId: 'p1', sessionSale: true, participants: [kSelf, kChild]),
      );
      stubSessions(deps.facility, extra: [for (var h = 8; h <= 22; h++) slot('s$h', tomorrow(h), booked: h == 21 ? 60 : 0)]);
      await pump(tester, size: const Size(320, 900), scale: 2, language: language, sessionSale: true, price: 300);
      expect(find.byType(SessionDayPicker), findsOneWidget);
      await show(tester, find.byType(SessionDayPicker));
      expect(tester.takeException(), isNull);
      // Uzun günde ilk beş saat; kalanı "Bütün saatleri göster" ile açılır.
      expect(find.textContaining('22:00–'), findsNothing);
      final all = find.textContaining(language == 'tr' ? 'Bütün saatleri göster' : 'Show all times');
      await show(tester, all);
      await tester.tap(all);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await show(tester, find.textContaining('22:00–'));
      await tester.tap(find.textContaining('22:00–'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
