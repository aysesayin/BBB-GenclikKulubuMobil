import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/opportunity.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/opportunities_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/view/opportunity_list_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'opp_fixtures.dart';
import 'test_app.dart';

/// Ekranlar 393 px'te taşmadan çizilir (açık + koyu), boş durum ve yaş kilidi görünür.
void main() {
  late MockOpportunityRepository repo;

  setUpAll(() async {
    registerFallbackValue(OpportunityFilter.nearby);
    await initializeDateFormatting('tr');
  });

  setUp(() {
    (repo, _) = mockRepo();
    when(
      () => repo.categories(),
    ).thenAnswer((_) async => const Success([OpportunityCategory(id: 'cat-ulasim', label: 'Ulaşım', icon: 'bus')]));
    when(() => repo.mine()).thenAnswer((_) async => Success(walletItems));
    when(
      () => repo.list(
        category: any(named: 'category'),
        filter: any(named: 'filter'),
        page: any(named: 'page'),
      ),
    ).thenAnswer((_) async => Success(demoList, meta: const PageMeta(page: 1, pageSize: 20, total: 4)));
    sl.registerSingleton<OpportunityRepository>(repo);
  });

  tearDown(() => sl.reset());

  final routes = <RouteBase>[
    GoRoute(path: Routes.opportunities, builder: (_, _) => const OpportunityListView(), routes: opportunitiesBranchRoutes),
    ...opportunitiesRootRoutes,
  ];

  for (final dark in [false, true]) {
    testWidgets('liste (${dark ? 'koyu' : 'açık'}): kartlar, başlıkta cüzdan yok, favoriler boş durumu', (tester) async {
      await pumpTestApp(
        tester,
        session: await testSession(member: true),
        routes: routes,
        initial: Routes.opportunities,
        theme: dark ? AppTheme.dark : null,
      );
      expect(find.textContaining('Cüzdan'), findsNothing);
      expect(find.text('4 fırsat'), findsOneWidget);
      expect(find.text('Başlık opp-burulas'), findsOneWidget);

      when(
        () => repo.list(
          category: any(named: 'category'),
          filter: any(named: 'filter'),
          page: any(named: 'page'),
        ),
      ).thenAnswer((_) async => Success([opp('x')], meta: const PageMeta(page: 1, pageSize: 20, total: 1)));
      await tester.ensureVisible(find.text('Favoriler'));
      await tester.tap(find.text('Favoriler'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Fırsatlara göz at'), findsOneWidget);
      await disposeApp(tester);
    });
  }

  testWidgets('arama: bulunamayınca boş durum; "Tüm fırsatlar" kutuyu ve listeyi geri getirir', (tester) async {
    when(
      () => repo.list(category: any(named: 'category'), filter: any(named: 'filter'), search: 'zzz', page: any(named: 'page')),
    ).thenAnswer((_) async => const Success([]));
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.opportunities);
    expect(find.text('Fırsat ya da firma adı'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Aramana uyan fırsat yok'), findsOneWidget);
    await tester.tap(find.text('Tüm fırsatlar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('zzz'), findsNothing);
    expect(find.text('4 fırsat'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('popüler fırsatın kartında rozet', (tester) async {
    when(
      () => repo.list(category: any(named: 'category'), filter: any(named: 'filter'), page: any(named: 'page')),
    ).thenAnswer((_) async => Success([opp('x').copyWith(isPopular: true)]));
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.opportunities);
    expect(find.text('Popüler'), findsNWidgets(2), reason: 'süzgeç çipi ve kart rozeti');
    await disposeApp(tester);
  });

  testWidgets('cüzdan: segmentler ve kupon kartları', (tester) async {
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.myOpportunities);
    expect(find.text('Aktif · 2'), findsOneWidget);
    expect(find.text('Kullanıldı · 1'), findsOneWidget);
    await tester.tap(find.text('Kullanıldı · 1'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('kullanıldı'), findsOneWidget);
    // C4 tasarımı: kullanılan fırsatın durum satırında kazanılan BU'AN.
    expect(find.textContaining('kullanıldı · +100 BUAN'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('detay: yaş uygun değilse CTA pasif ve gerekçe görünür', (tester) async {
    when(() => repo.detail('opp-dilokulu')).thenAnswer((_) async => Success(detailOf(opp('opp-dilokulu'), eligible: false, minAge: 18)));
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.opportunity('opp-dilokulu'));
    expect(find.text('Bu içerik 18–30 yaş için'), findsOneWidget);
    await tester.tap(find.text('Fırsatı Yakala'));
    await tester.pump();
    verifyNever(() => repo.claim(any()));
    await disposeApp(tester);
  });
}
