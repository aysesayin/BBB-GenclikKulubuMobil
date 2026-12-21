import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/view/league_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/league_widgets.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

/// Lig seçici: başka ligin sıralaması salt okunur açılır, kişinin sırası ve ayarı görünmez, "Kendi ligime dön" geri getirir.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerFallbackValue(BuanLeagueScope.global);
  });

  const names = {1: 'Bronz', 2: 'Gümüş', 3: 'Altın', 4: 'Elmas', 5: 'Efsane'};
  BuanLeague at(int shown, {bool empty = false}) => league().copyWith(
    tiers: [for (final MapEntry(:key, :value) in names.entries) BuanLeagueTier(order: key, name: value, mine: key == 2)],
    ownTier: 2,
    shownTier: shown,
    tierName: names[shown]!,
    promoteTo: names[shown + 1],
    relegateTo: names[shown - 1],
    districtBrowsable: false,
    serverZones: true,
    me: shown == 2 ? league().me : null,
    entries: empty ? const [] : [for (final e in league().entries) shown == 2 ? e : e.copyWith(isMe: false)],
  );

  Future<void> pump(WidgetTester tester, {bool dark = false, double scale = 1, int? balance}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockBuanRepository(balance: balance);
    when(() => repo.points(page: any(named: 'page'))).thenAnswer((_) async => const Failure(UnavailableException()));
    when(repo.childLeagues).thenAnswer((_) async => const Success([]));
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
        tier: any(named: 'tier'),
      ),
    ).thenAnswer((i) async {
      final tier = i.namedArguments[#tier] as int? ?? 2;
      return Success(at(tier, empty: tier == 5));
    });
    if (sl.isRegistered<BuanRepository>()) sl.unregister<BuanRepository>();
    sl.registerSingleton<BuanRepository>(repo);
    final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const LeagueView())]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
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
    );
    await settle(tester);
  }

  testWidgets('başka lig açılır ve kendi ligine dönülür', (tester) async {
    await pump(tester);
    // Bütün ligler; kişinin liginde rozet. Kapsam sekmeleri merdivenin altında, "Arkadaşlar" yok.
    for (final name in names.values) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Senin ligin'), findsOneWidget);
    expect(find.bySemanticsLabel('Gümüş, senin ligin'), findsOneWidget);
    expect(find.byType(SegmentedTabs), findsOneWidget);
    expect(tester.getTopLeft(find.text('Gümüş')).dy, lessThan(tester.getTopLeft(find.byType(SegmentedTabs)).dy));
    expect(tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).labels, ['Genel', 'İlçe']);
    expect(find.text('Arkadaşlar'), findsNothing);
    expect(find.byType(LeagueMeBar), findsOneWidget);

    await tester.ensureVisible(find.text('Altın'));
    await tester.tap(find.text('Altın'));
    await settle(tester);
    expect(find.textContaining('izliyorsun'), findsOneWidget);
    expect(find.textContaining("ilk 10 Elmas Lig'e yükselir"), findsOneWidget);
    expect(find.byType(LeagueMeBar), findsNothing);
    expect(find.byType(SegmentedTabs), findsNothing);

    await tester.tap(find.text('Kendi ligime dön'));
    await settle(tester);
    expect(find.textContaining('izliyorsun'), findsNothing);
    expect(find.byType(LeagueMeBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('haftalık puan "bu hafta" yazar, toplam puan yalnız "Sen" satırında', (tester) async {
    await pump(tester, balance: 12450);
    // Podyumda üç kişi ve "Sen" satırı.
    expect(find.text('bu hafta'), findsNWidgets(4));
    expect(find.descendant(of: find.byType(LeagueMeBar), matching: find.text('5.600')), findsOneWidget);
    expect(find.descendant(of: find.byType(LeagueMeBar), matching: find.text('Toplam 12.450 BUAN')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^14\. sıra, Sen, bu hafta 5\.600 BUAN\. Toplam 12\.450 BUAN')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Bu haftaki puan'), 100, scrollable: find.byType(Scrollable).last);
    expect(find.text('Bu haftaki puan'), findsOneWidget);
  });

  testWidgets('toplam puan okunamazsa satırı çizilmez', (tester) async {
    await pump(tester);
    expect(find.textContaining('Toplam'), findsNothing);
    expect(find.byType(LeagueMeBar), findsOneWidget);
  });

  testWidgets('boş lig hata ya da davet metni göstermez', (tester) async {
    await pump(tester, dark: true);
    await tester.ensureVisible(find.text('Efsane'));
    await tester.tap(find.text('Efsane'));
    await settle(tester);
    expect(find.textContaining('Bu ligde bu hafta henüz kimse yok.'), findsOneWidget);
    expect(find.text('Kendi ligime dön'), findsOneWidget);
    expect(find.textContaining('davet et'), findsNothing);
  });

  testWidgets('büyük yazıda taşmaz', (tester) async {
    await pump(tester, scale: 1.6, balance: 1234567);
    await tester.ensureVisible(find.text('Altın'));
    await tester.tap(find.text('Altın'));
    await settle(tester);
    expect(find.textContaining('izliyorsun'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// Geri sayım sürdüğü için `pumpAndSettle` bitmez.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}
