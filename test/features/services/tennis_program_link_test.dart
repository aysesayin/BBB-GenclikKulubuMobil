// Tenis ürünü ve spor okulu branş kartı diğer seçenekler gibi program sayfasını açar, takvimi değil: canlıdaki tek
// tenis ürünü (kort kiralama, `kayitModeli: SEANS`) takvimde bu hafta seanssız olunca boş takvimde "bulunamıyordu"
// (18 Ara 2026). Saat program sayfasındaki Başvur'la seans ekranında seçilir.
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/features/services/sports_school/view_model/sports_school_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/sports_school/widgets/branch_programs.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/view_model/tennis_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/widgets/tennis_list.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'svc_fixtures.dart';

void main() {
  late UiPrefsController prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = UiPrefsController(await CacheStore.create());
  });

  /// [page] başlangıç sayfası; program sayfası ve takvim yerine adlarını yazan düz sayfalar.
  Future<void> pumpApp(WidgetTester tester, Widget page) async {
    final router = GoRouter(
      initialLocation: '/test',
      routes: [
        GoRoute(path: '/test', builder: (_, _) => Scaffold(body: SingleChildScrollView(child: page))),
        GoRoute(path: '/etkinlik/:id', builder: (_, s) => Text('program ${s.pathParameters['id']}')),
        GoRoute(path: '/seans/:id', builder: (_, s) => Text('takvim ${s.pathParameters['id']}')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp.router(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
  }

  test('program sayfası yolu', () => expect(Routes.event('k1'), '/etkinlik/k1'));

  testWidgets('Tenis: kort kiralamaya dokununca program sayfası açılır, takvim değil', (tester) async {
    final repo = MockFacilityRepository();
    when(repo.tennisProducts).thenAnswer(
      (_) async => const Success([TennisProduct(id: 'k1', itemId: 'k1', name: '3. Açık Kort Kiralama', subtitle: 'Açık Kort')]),
    );
    final vm = TennisViewModel(repo);
    addTearDown(vm.dispose);
    await vm.load();

    await pumpApp(
      tester,
      ChangeNotifierProvider<TennisViewModel>.value(value: vm, child: const TennisList(ageGroupId: null)),
    );
    await tester.tap(find.text('3. Açık Kort Kiralama'));
    await tester.pumpAndSettle();

    expect(find.text('program k1'), findsOneWidget);
    expect(find.textContaining('takvim'), findsNothing);
  });

  testWidgets('Spor Okulları: seansla satılan (kort kiralama) branş kartı da program sayfasını açar', (tester) async {
    const tile = BranchTile(
      SportBranch(id: 'b', name: 'Tenis'),
      BranchOffer(termId: 't', ageGroupId: 'a', itemId: 'k1', left: 1, sessionSale: true),
    );
    await pumpApp(
      tester,
      Builder(builder: (context) => TextButton(onPressed: () => openBranch(context, tile), child: const Text('Tenis'))),
    );
    await tester.tap(find.text('Tenis'));
    await tester.pumpAndSettle();

    expect(find.text('program k1'), findsOneWidget);
    expect(find.textContaining('takvim'), findsNothing);
  });
}
