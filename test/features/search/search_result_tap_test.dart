// Aramada havuz / kurs / tenis sonucuna dokunma program sayfasını açar (16 Ara 2026): havuz sonucu seans ekranını
// programın adıyla açıyordu, seans ucu adı tanımadığı için ekran hata veriyordu.
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_response.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_result.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/search_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/search/view_model/search_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/search/widgets/search_results.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

class _MockSearchRepository extends Mock implements SearchRepository {}

// Canlı `GET arama` biçimi: havuz `/havuzlar/{tesis}/{slug}` → sessions, spor okulu / tenis `/programlar/{slug}` → event.
const _pool = SearchResult(
  id: 'gursu-yuzme-havuzu-altyapi-5-donem',
  type: SearchResultType.program,
  title: 'Gürsu Yüzme Havuzu – Altyapı – 5. Dönem',
  category: 'havuz',
  link: AppLink(type: 'sessions', id: 'gursu-yuzme-havuzu-altyapi-5-donem'),
);
const _tennis = SearchResult(
  id: '3-acik-kort-kiralama',
  type: SearchResultType.program,
  title: '3 Açık Kort Kiralama',
  category: 'tenis',
  link: AppLink(type: 'event', id: '3-acik-kort-kiralama'),
);

void main() {
  late _MockSearchRepository repo;

  setUp(() {
    repo = _MockSearchRepository();
    when(() => repo.grouped(any(), category: any(named: 'category'), offset: any(named: 'offset'), countAsPage: any(named: 'countAsPage')))
        .thenAnswer(
      (_) async => const Success(
        SearchResponse(
          groups: [
            SearchGroupData(category: 'havuz', total: 1, items: [_pool]),
            SearchGroupData(category: 'tenis', total: 1, items: [_tennis]),
          ],
        ),
      ),
    );
    when(() => repo.reportClick(query: any(named: 'query'), category: any(named: 'category'), countAsPage: any(named: 'countAsPage')))
        .thenAnswer((_) async {});
    when(() => repo.addRecent(any())).thenAnswer((_) async => const ['havuz']);
  });

  Future<GoRouter> pumpResults(WidgetTester tester) async {
    final vm = SearchViewModel(repo);
    await vm.submit('havuz');
    final router = GoRouter(
      initialLocation: '/arama',
      routes: [
        GoRoute(
          path: '/arama',
          builder: (_, _) => ChangeNotifierProvider.value(
            value: vm,
            child: Scaffold(body: SearchResultsPane(onPick: (_) {})),
          ),
        ),
        GoRoute(path: '/etkinlik/:id', builder: (_, s) => Scaffold(body: Text('program ${s.pathParameters['id']}'))),
        GoRoute(path: '/seans/:id', builder: (_, s) => Scaffold(body: Text('seans ${s.pathParameters['id']}'))),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return router;
  }

  // `push` üstte ayrı eşleşme bırakır; en üstteki ekranın yolu.
  String location(GoRouter r) => r.routerDelegate.currentConfiguration.last.matchedLocation;

  testWidgets('havuz sonucu program sayfasını adıyla açar (seans ekranı değil)', (tester) async {
    final router = await pumpResults(tester);
    await tester.tap(find.text(_pool.title));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(location(router), Routes.event('gursu-yuzme-havuzu-altyapi-5-donem'));
    expect(find.text('program gursu-yuzme-havuzu-altyapi-5-donem'), findsOneWidget);
    verifyNever(() => repo.programIdForSlug(any()));
  });

  testWidgets('tenis / spor okulu sonucu da program sayfasını beklemeden açar', (tester) async {
    final router = await pumpResults(tester);
    await tester.tap(find.text(_tennis.title));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(location(router), Routes.event('3-acik-kort-kiralama'));
    expect(find.text('program 3-acik-kort-kiralama'), findsOneWidget);
    verifyNever(() => repo.programIdForSlug(any()));
  });
}
