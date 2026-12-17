import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_next_button.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Oyun sonu "Sıradaki" düğmesi: turda olmayan oyunda yok, sıradaki adıma geçer, tur bitince özete götürür.
void main() {
  late DailyTourController tour;
  // 16 Aralık 2026'nın turu: Bursa Yapbozu, Dörtlü Bul, Hangisi Daha Eski?
  final now = DateTime(2026, 12, 16, 10);
  const catalog = [
    Game(id: GameIds.dailyWord, title: 'Günün Kelimesi', kind: GameKind.dailyWord, reward: 100, playsPerDay: 1, playsLeft: 1),
    Game(id: GameIds.whereIsIt, title: 'Nerede Bu?', kind: GameKind.whereIsIt),
    Game(id: GameIds.puzzle, title: 'Bursa Yapbozu', kind: GameKind.puzzle),
    Game(id: GameIds.groups, title: 'Dörtlü Bul', kind: GameKind.groups),
    Game(id: GameIds.older, title: 'Hangisi Daha Eski?', kind: GameKind.older),
  ];
  late List<Object?> extras;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await sl.reset();
    tour = DailyTourController(await CacheStore.create(), clock: () => now);
    sl.registerSingleton<DailyTourController>(tour);
    extras = [];
  });

  tearDown(() => sl.reset());

  Future<void> finish(WidgetTester t, String id, {bool success = true}) =>
      t.runAsync(() => tour.markFinished(id, GameFinish(sessionId: id, durationMs: 1, success: success, summary: 'X · 1')));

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
        for (final id in DailyTourController.pool)
          GoRoute(
            path: GameRoutes.of(id)!,
            builder: (_, s) {
              extras.add(s.extra);
              return Scaffold(
                body: Column(children: [Text('oyun:$id'), TourNextButton(gameId: id)]),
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

  testWidgets('turda olmayan oyun: bitse de düğme yok', (t) async {
    await pumpGame(t, GameIds.dailyWord);
    await finish(t, GameIds.dailyWord);
    await t.pump();
    expect(find.byType(AppButton), findsNothing);
    // Sonuç paneli boşluğunu yüksekliği 0 olan `next`e bakarak kaldırır.
    expect(t.getSize(find.byType(TourNextButton)).height, 0);
  });

  testWidgets('turdaki oyun bitince "Sıradaki" görünür; dokununca bu ekran sıradaki oyunla değişir', (t) async {
    await t.runAsync(() => tour.load(catalog));
    final router = await pumpGame(t, GameIds.puzzle);
    expect(find.byType(AppButton), findsNothing, reason: 'oyun bitmeden yok');

    await finish(t, GameIds.puzzle, success: false);
    await t.pump();
    expect(find.text('Sıradaki: Dörtlü Bul'), findsOneWidget, reason: 'bitiş çalışır çalışmaz, kayıp da sayılır');

    await t.tap(find.text('Sıradaki: Dörtlü Bul'));
    await t.pumpAndSettle();
    expect(find.text('oyun:${GameIds.groups}'), findsOneWidget);
    expect((extras.last! as Game).id, GameIds.groups, reason: 'katalogdaki oyun extra olarak gider');
    expect(find.byType(AppButton), findsNothing, reason: 'Dörtlü Bul henüz bitmedi');

    // Geri: önceki oyuna değil, oyunun açıldığı sayfaya.
    router.pop();
    await t.pumpAndSettle();
    expect(find.text('ana'), findsOneWidget);
    expect(find.text('oyun:${GameIds.puzzle}'), findsNothing);
  });

  testWidgets('derin bağlantıyla atlanan adımdan sonra sıradaki bitmemiş adım; katalogsuz da çalışır', (t) async {
    await finish(t, GameIds.older);
    await pumpGame(t, GameIds.older);
    expect(find.text('Sıradaki: Bursa Yapbozu'), findsOneWidget);
    await t.tap(find.text('Sıradaki: Bursa Yapbozu'));
    await t.pumpAndSettle();
    expect(find.text('oyun:${GameIds.puzzle}'), findsOneWidget);
    expect(extras.last, isNull, reason: 'katalog yüklenmediyse ekran extra\'sız açılır');
  });

  testWidgets('tur bitince "Tur tamam · Özeti gör" Oyunlar sayfasına götürür', (t) async {
    await finish(t, GameIds.puzzle);
    await finish(t, GameIds.groups);
    await pumpGame(t, GameIds.older);
    expect(find.text('Sıradaki: Hangisi Daha Eski?'), findsNothing);
    expect(find.byType(AppButton), findsNothing);

    await finish(t, GameIds.older);
    await t.pump();
    expect(find.text('Tur tamam · Özeti gör'), findsOneWidget);
    await t.tap(find.text('Tur tamam · Özeti gör'));
    await t.pumpAndSettle();
    expect(find.text('oyunlar sayfası'), findsOneWidget);
  });

  testWidgets('tur kayıtlı değilse (DI yok) hiçbir şey çizmez', (t) async {
    await sl.reset();
    await t.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: TourNextButton(gameId: GameIds.puzzle)),
      ),
    );
    expect(find.byType(SizedBox), findsWidgets);
    expect(find.byType(AppButton), findsNothing);
    expect(t.getSize(find.byType(TourNextButton)).height, 0);
  });
}
