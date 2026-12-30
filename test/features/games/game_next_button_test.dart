import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_next_button.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Oyun sonu düğmesi: bugün puanı alınmamış sıradaki oyun; kalmadıysa "Oyunlara dön"; katalog ya da kayıt yoksa yok.
void main() {
  late GameDayController day;
  const catalog = [
    Game(id: GameIds.dailyWord, title: 'k', kind: GameKind.dailyWord, reward: 5, playsPerDay: 1, playsLeft: 1),
    Game(id: GameIds.puzzle, title: 'y', kind: GameKind.puzzle, reward: 5, playsPerDay: 1, playsLeft: 1),
    Game(id: GameIds.speedTap, title: 'h', kind: GameKind.speedTap, reward: 5, playsPerDay: 1, playsLeft: 1),
  ];
  late List<Object?> extras;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await sl.reset();
    day = GameDayController(await CacheStore.create(), clock: () => DateTime(2026, 12, 30, 10));
    sl.registerSingleton<GameDayController>(day);
    extras = [];
  });

  tearDown(() => sl.reset());

  /// Ana sayfa → [first] oyununun ekranı (sonuç panelinde düğme).
  Future<GoRouter> pumpGame(WidgetTester t, String first) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (c, _) => Scaffold(
            body: TextButton(onPressed: () => c.push(GameRoutes.of(first)!), child: const Text('ana')),
          ),
        ),
        GoRoute(path: Routes.games, builder: (_, _) => const Scaffold(body: Text('oyunlar sayfası'))),
        for (final g in catalog)
          GoRoute(
            path: GameRoutes.of(g.id)!,
            builder: (_, s) {
              extras.add(s.extra);
              return Scaffold(
                body: Column(children: [Text('oyun:${g.id}'), GameNextButton(gameId: g.id)]),
              );
            },
          ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await t.tap(find.text('ana'));
    await t.pumpAndSettle();
    expect(find.text('oyun:$first'), findsOneWidget);
    return router;
  }

  testWidgets('sıradaki oyun: ikonu solda, ok sağda; dokununca bu ekran onunla değişir, geri açıldığı sayfaya döner', (t) async {
    await t.runAsync(() => day.load(catalog));
    final router = await pumpGame(t, GameIds.dailyWord);
    final button = t.widget<AppButton>(find.byType(AppButton));
    expect(button.label, 'Sıradaki: Bursa Yapbozu');
    expect((button.icon, button.trailingIcon), (GameLook.iconOf(GameIds.puzzle), AppIcons.chevronRight));
    await t.tap(find.byType(AppButton));
    await t.pumpAndSettle();
    expect(find.text('oyun:${GameIds.puzzle}'), findsOneWidget);
    expect(extras.last, catalog[1], reason: 'katalogdaki oyun extra olarak gider');
    router.pop();
    await t.pumpAndSettle();
    expect(find.text('ana'), findsOneWidget);
  });

  testWidgets('puan alınınca kendiliğinden güncellenir; kalmayınca "Oyunlara dön" Oyunlar sayfasına götürür', (t) async {
    await t.runAsync(() => day.load(catalog));
    await pumpGame(t, GameIds.dailyWord);
    await t.runAsync(() => day.markClaimed(GameIds.puzzle));
    await t.pump();
    expect(find.text('Sıradaki: Hızlı Parmak'), findsOneWidget);
    await t.runAsync(() => day.markClaimed(GameIds.speedTap));
    await t.pump();
    expect(find.text('Oyunlara dön'), findsOneWidget);
    await t.tap(find.text('Oyunlara dön'));
    await t.pumpAndSettle();
    expect(find.text('oyunlar sayfası'), findsOneWidget);
  });

  testWidgets('katalog yüklenmediyse, puan veren oyun yoksa ya da kayıt yoksa hiçbir şey çizmez (yükseklik 0)', (t) async {
    await pumpGame(t, GameIds.dailyWord);
    expect(find.byType(AppButton), findsNothing);
    expect(t.getSize(find.byType(GameNextButton)).height, 0);
    await t.runAsync(() => day.load([for (final g in catalog) g.copyWith(reward: 0)]));
    await t.pump();
    expect(t.getSize(find.byType(GameNextButton)).height, 0);
    await t.pumpWidget(const SizedBox());
    await sl.reset();
    await pumpGame(t, GameIds.dailyWord);
    expect(t.getSize(find.byType(GameNextButton)).height, 0);
  });
}
