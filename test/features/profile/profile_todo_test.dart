import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_document.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/todo/view_model/profile_todo_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/todo/widgets/profile_todo_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'helpers.dart';
import 'todo_fakes.dart';

UserDocument _doc(String name, DateTime? until, [DocumentState state = DocumentState.active]) =>
    UserDocument(id: name, fileName: name, state: state, createdAt: DateTime(2026), validUntil: until);

/// Profil › Yapılacaklar: bekleyen program anketi, 30 gün içinde dolacak belge, sonucu beklenen indirim.
void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  late MockProfileRepository profile;
  late FakeSurveyRepository surveys;

  setUp(() {
    profile = MockProfileRepository();
    surveys = FakeSurveyRepository();
    when(profile.documents).thenAnswer((_) async => const Success([]));
    when(profile.discounts).thenAnswer((_) async => const Success([]));
  });

  ProfileTodoViewModel build() => ProfileTodoViewModel(profile, surveys, now: () => DateTime(2026, 12, 21, 15));

  test('yalnız iş bekleyenler sayılır, en yakın belge önce', () async {
    surveys.items = const [
      SurveySummary(id: 's1', programName: 'Yüzme'),
      SurveySummary(id: 's2', general: true),
      SurveySummary(id: 's3', answered: true),
    ];
    when(profile.documents).thenAnswer(
      (_) async => Success([
        _doc('30-gun', DateTime(2027, 1, 20)),
        _doc('31-gun', DateTime(2027, 1, 21)),
        _doc('bugun', DateTime(2026, 12, 21)),
        _doc('dun', DateTime(2026, 12, 20)),
        _doc('suresiz', null),
        _doc('reddedildi', DateTime(2026, 12, 25), DocumentState.rejected),
      ]),
    );
    when(profile.discounts).thenAnswer(
      (_) async => const Success([
        UserDiscount(id: 'i1', typeId: 't', typeName: 'Öğrenci'),
        UserDiscount(id: 'i2', typeId: 't', status: DiscountStatus.approved),
      ]),
    );
    final vm = build();
    await vm.load();
    expect(vm.surveys.map((s) => s.id), ['s1']);
    expect([for (final d in vm.documents) (d.document.id, d.daysLeft)], [('bugun', 0), ('30-gun', 30)]);
    expect(vm.discounts.map((d) => d.id), ['i1']);
    expect(vm.count, 4);
  });

  test('okunamayan kaynak yok sayılır', () async {
    surveys.items = const [SurveySummary(id: 's1')];
    when(profile.documents).thenAnswer((_) async => const Failure(NetworkException()));
    when(profile.discounts).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = build();
    await vm.load();
    expect(vm.count, 1);
  });

  Future<void> pump(WidgetTester tester, {bool dark = false, bool large = false, double scale = 1}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = build();
    await vm.load();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(body: SingleChildScrollView(child: ProfileTodoCard(large: large))),
        ),
        GoRoute(
          path: '/profil/:sayfa',
          builder: (_, s) => Scaffold(body: Text('sayfa ${s.pathParameters['sayfa']}')),
          routes: [GoRoute(path: ':id', builder: (_, s) => Scaffold(body: Text('anket ${s.pathParameters['id']}')))],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileTodoViewModel>.value(
        value: vm,
        child: MaterialApp.router(
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('iş yoksa kart yok', (tester) async {
    await pump(tester);
    expect(find.text('Yapılacaklar'), findsNothing);
  });

  testWidgets('satır ilgili sayfayı açar, dönünce kart yenilenir', (tester) async {
    surveys.items = [SurveySummary(id: 's1', programName: 'Yüzme Kursu', deadline: DateTime(2026, 12, 24))];
    when(profile.documents).thenAnswer((_) async => Success([_doc('veli.pdf', DateTime(2026, 12, 24))]));
    await pump(tester);
    expect(find.text('2 iş'), findsOneWidget);
    expect(find.text('Son gün: 24 Aralık'), findsOneWidget);
    expect(find.text('3 gün kaldı'), findsOneWidget);
    await tester.tap(find.text('Anket seni bekliyor: Yüzme Kursu'));
    await tester.pumpAndSettle();
    expect(find.text('anket s1'), findsOneWidget);
    // Anket yanıtlandı.
    surveys.items = const [];
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();
    expect(find.text('1 iş'), findsOneWidget);
    expect(find.textContaining('Anket'), findsNothing);
  });

  for (final (dark, large) in [(false, false), (true, true)]) {
    testWidgets('büyük yazıda taşmaz (${dark ? 'koyu' : 'açık'}${large ? ', Kolay görünüm' : ''})', (tester) async {
      surveys.items = const [SurveySummary(id: 's1', programName: 'Mihraplı Yüzme Kursu Güz Dönemi')];
      when(profile.discounts).thenAnswer((_) async => const Success([UserDiscount(id: 'i1', typeId: 't', typeName: 'Şehit ve gazi yakını')]));
      await pump(tester, dark: dark, large: large, scale: 2);
      expect(find.text('Sonuç bekleniyor.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
