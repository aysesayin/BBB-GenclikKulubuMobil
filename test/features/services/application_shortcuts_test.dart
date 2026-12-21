import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/features/places/utils/directions.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/application_calendar.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/application_shortcuts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  // Sal + Per 17:00–19:30, 5 Ocak (Salı) – 27 Şubat 2027.
  final schedule = LessonSchedule(
    startsOn: DateTime(2027, 1, 4),
    endsOn: DateTime(2027, 2, 27),
    startTime: '17:00',
    endTime: '19:30',
    weekdays: const [2, 4],
  );
  final app = Application(
    id: 'k1',
    title: 'Yüzme Kursu',
    status: ApplicationStatus.approved,
    placeName: 'Mihraplı Havuzu',
    placeAddress: 'Osmangazi/Bursa',
    schedule: schedule,
  );
  final before = DateTime.utc(2026, 12, 21, 9);

  group('takvime yazılacak dersler', () {
    test('Android: tek etkinlik, ilk ders günü, haftalık BYDAY ve dönem sonu', () {
      final (day, e) = applicationCalendarEvents(app, now: before, perWeekday: false).single;
      expect(day, DateTime.tuesday);
      expect(e.startDate.toUtc(), DateTime.utc(2027, 1, 5, 14), reason: 'İstanbul 17.00');
      expect(e.endDate.toUtc(), DateTime.utc(2027, 1, 5, 16, 30));
      expect(e.location, 'Mihraplı Havuzu, Osmangazi/Bursa');
      expect(e.timeZone, 'Europe/Istanbul');
      expect(e.recurrence?.rRule, 'FREQ=WEEKLY;BYDAY=TU,TH;UNTIL=20270227T205959Z');
    });

    test('iOS: her ders günü ayrı etkinlik', () {
      final events = applicationCalendarEvents(app, now: before, perWeekday: true);
      expect(events.map((e) => e.$1), [DateTime.tuesday, DateTime.thursday]);
      expect(events.last.$2.startDate.toUtc(), DateTime.utc(2027, 1, 7, 14));
      expect(events.last.$2.recurrence?.frequency, Frequency.weekly);
      expect(events.last.$2.recurrence?.endDate?.toUtc(), DateTime.utc(2027, 2, 27, 20, 59, 59));
    });

    test('dönem sürerken geçmiş dersler yazılmaz; bitince boş', () {
      final mid = applicationCalendarEvents(app, now: DateTime.utc(2027, 1, 20, 9), perWeekday: false).single.$2;
      expect(mid.startDate.toUtc(), DateTime.utc(2027, 1, 21, 14), reason: 'çarşambadan sonraki perşembe');
      expect(applicationCalendarEvents(app, now: DateTime.utc(2027, 2, 26, 9), perWeekday: false), isEmpty);
      expect(applicationCalendarEvents(app, now: DateTime.utc(2027, 3, 5), perWeekday: false), isEmpty);
    });

    test('seans: tek gün, yineleme yok; eksik ya da tutarsız takvimde boş', () {
      final one = schedule.copyWith(startsOn: DateTime(2027, 1, 8), endsOn: DateTime(2027, 1, 8), weekdays: const []);
      final e = applicationCalendarEvents(app.copyWith(schedule: one), now: before, perWeekday: true).single.$2;
      expect((e.startDate.toUtc(), e.recurrence), (DateTime.utc(2027, 1, 8, 14), null));
      for (final s in [null, schedule.copyWith(weekdays: const []), schedule.copyWith(endTime: '17:00')]) {
        expect(applicationCalendarEvents(app.copyWith(schedule: s), now: before, perWeekday: false), isEmpty);
      }
    });
  });

  test('adresle yol tarifi', () {
    expect(
      directionsUriForAddress(' Mihraplı Havuzu, Osmangazi/Bursa ').toString(),
      'https://www.google.com/maps/dir/?api=1&destination=Mihrapl%C4%B1%20Havuzu%2C%20Osmangazi%2FBursa',
    );
    expect(directionsUriForAddress('  '), isNull);
  });

  Future<void> pump(WidgetTester tester, Application app, {TextScaler scaler = TextScaler.noScaling}) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => Scaffold(body: ApplicationShortcuts(app: app, now: before))),
        GoRoute(path: '/etkinlik/:id', builder: (_, s) => Scaffold(body: Text('program ${s.pathParameters['id']}'))),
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
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: scaler), child: child!),
        routerConfig: router,
      ),
    );
    await tester.pump();
  }

  testWidgets('onaylı kayıtta takvim ve yol tarifi; bilgisi olmayan çizilmez', (tester) async {
    await pump(tester, app);
    expect(find.text('Takvime ekle'), findsOneWidget);
    expect(find.text('Yol tarifi'), findsOneWidget);
    expect(find.text('Yeni döneme kaydol'), findsNothing);

    await pump(tester, app.copyWith(schedule: null));
    expect(find.text('Takvime ekle'), findsNothing);
    expect(find.text('Yol tarifi'), findsOneWidget);

    await pump(tester, app.copyWith(placeAddress: null));
    expect(find.text('Yol tarifi'), findsNothing);
    await pump(tester, app.copyWith(placeAddress: null, placeLat: 40.2, placeLng: 29.0));
    expect(find.text('Yol tarifi'), findsOneWidget);

    for (final s in [ApplicationStatus.pendingPayment, ApplicationStatus.waitlist, ApplicationStatus.cancelled]) {
      await pump(tester, app.copyWith(status: s));
      expect(find.byType(Text), findsNothing, reason: s.name);
    }
  });

  testWidgets('Yeni döneme kaydol önerilen programı açar; büyük yazıda taşmaz', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(
      tester,
      app.copyWith(status: ApplicationStatus.attended, nextTermLink: const AppLink(type: 'event', id: 'bahar')),
      scaler: const TextScaler.linear(2),
    );
    expect(find.text('Takvime ekle'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Yeni döneme kaydol'));
    await tester.pumpAndSettle();
    expect(find.text('program bahar'), findsOneWidget);
  });

  testWidgets('iOS: birden çok ders gününde gün sorulur ve seçilen gün eklenir', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final sent = <MethodCall>[];
    const channel = MethodChannel('add_2_calendar');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      sent.add(c);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await pump(tester, app);
    await tester.tap(find.text('Takvime ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Hangi günü ekleyelim?'), findsOneWidget);
    expect(find.text('Salı · 17:00–19:30'), findsOneWidget);
    await tester.tap(find.text('Perşembe · 17:00–19:30'));
    await tester.pumpAndSettle();
    expect((sent.single.arguments as Map)['startDate'], DateTime.utc(2027, 1, 7, 14).millisecondsSinceEpoch);
    debugDefaultTargetPlatformOverride = null;
  });
}
