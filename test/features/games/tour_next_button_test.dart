import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/daily_tour_card.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_next_button.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_result_note.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Oyun sonu "Sıradaki" düğmesi: turda olmayan oyunda yok, sıradaki adıma geçer, tur bitince özete götürür; üstünde
/// turun durumu (ayrıntısı `tour_result_note_test.dart`).
///
/// Turun oyunları havuzdan güne göre seçilir (havuz büyüdükçe değişir): adımlar sabit yazılmaz, `DailyTourController.pick`
/// ile hesaplanır.
void main() {
  late DailyTourController tour;
  late AppLocalizations l;
  final now = DateTime(2026, 12, 16, 10);
  const catalog = [
    Game(id: GameIds.dailyWord, title: 'Günün Kelimesi', kind: GameKind.dailyWord, reward: 100, playsPerDay: 1, playsLeft: 1),
    Game(id: GameIds.whereIsIt, title: 'Nerede Bu?', kind: GameKind.whereIsIt),
    Game(id: GameIds.puzzle, title: 'Bursa Yapbozu', kind: GameKind.puzzle),
    Game(id: GameIds.groups, title: 'Dörtlü Bul', kind: GameKind.groups),
    Game(id: GameIds.older, title: 'Hangisi Daha Eski?', kind: GameKind.older),
  ];
  late List<Object?> extras;

  // Katalogsuz (derin bağlantı) tur: havuzun tamamından; katalogla: katalogdaki havuz oyunlarından.
  final bare = DailyTourController.pick(now, DailyTourController.availableIn(null));
  final withCatalog = DailyTourController.pick(now, DailyTourController.availableIn(catalog));
  String nextLabel(String id) => l.gameTourNext(DailyTourCard.nameOf(l, id));

  setUpAll(() async => l = await AppLocalizations.delegate.load(const Locale('tr')));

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
        GoRoute(
          path: Routes.games,
          builder: (_, _) => const Scaffold(body: Text('oyunlar sayfası')),
        ),
        for (final id in DailyTourController.pool)
          GoRoute(
            path: GameRoutes.of(id)!,
            builder: (_, s) {
              extras.add(s.extra);
              return Scaffold(
                body: Column(
                  children: [
                    Text('oyun:$id'),
                    TourNextButton(gameId: id),
                  ],
                ),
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
    final outside = DailyTourController.pool.firstWhere((id) => !bare.contains(id));
    await pumpGame(t, outside);
    await finish(t, outside);
    await t.pump();
    expect(find.byType(AppButton), findsNothing);
    // Sonuç paneli boşluğunu yüksekliği 0 olan `next`e bakarak kaldırır.
    expect(t.getSize(find.byType(TourNextButton)).height, 0);
  });

  testWidgets('turdaki oyun bitince "Sıradaki" görünür; dokununca bu ekran sıradaki oyunla değişir', (t) async {
    await t.runAsync(() => tour.load(catalog));
    final [first, second, _] = withCatalog;
    final router = await pumpGame(t, first);
    expect(find.byType(AppButton), findsNothing, reason: 'oyun bitmeden yok');

    await finish(t, first, success: false);
    await t.pump();
    expect(find.text(nextLabel(second)), findsOneWidget, reason: 'bitiş çalışır çalışmaz, kayıp da sayılır');
    // Sıradaki oyunun ikonu solda, ok sağda.
    final button = t.widget<AppButton>(find.byType(AppButton));
    expect(button.icon, GameLook.iconOf(second));
    expect(button.trailingIcon, AppIcons.chevronRight);

    await t.tap(find.text(nextLabel(second)));
    await t.pumpAndSettle();
    expect(find.text('oyun:$second'), findsOneWidget);
    expect((extras.last! as Game).id, second, reason: 'katalogdaki oyun extra olarak gider');
    expect(find.byType(AppButton), findsNothing, reason: 'ikinci oyun henüz bitmedi');

    // Geri: önceki oyuna değil, oyunun açıldığı sayfaya.
    router.pop();
    await t.pumpAndSettle();
    expect(find.text('ana'), findsOneWidget);
    expect(find.text('oyun:$first'), findsNothing);
  });

  testWidgets('düğmenin üstünde turun durumu (TourResultNote), 12 px arayla; düğme aynı', (t) async {
    await t.runAsync(() => tour.load(catalog));
    final [first, second, _] = withCatalog;
    await pumpGame(t, first);
    expect(t.getSize(find.byType(TourNextButton)).height, 0, reason: 'oyun bitmeden not da yok');

    await finish(t, first);
    await t.pump();
    expect(find.descendant(of: find.byType(TourNextButton), matching: find.byType(TourResultNote)), findsOneWidget);
    expect(find.text('Günün Turu: 1/3 doğru'), findsOneWidget);
    expect(find.byType(AppButton), findsOneWidget);
    expect(find.text(nextLabel(second)), findsOneWidget);
    expect(t.getRect(find.byType(AppButton)).top - t.getRect(find.byType(TourResultNote)).bottom, 12);
  });

  testWidgets('derin bağlantıyla atlanan adımdan sonra sıradaki bitmemiş adım; katalogsuz da çalışır', (t) async {
    final [first, _, last] = bare;
    await finish(t, last);
    await pumpGame(t, last);
    expect(find.text(nextLabel(first)), findsOneWidget);
    await t.tap(find.text(nextLabel(first)));
    await t.pumpAndSettle();
    expect(find.text('oyun:$first'), findsOneWidget);
    expect(extras.last, isNull, reason: 'katalog yüklenmediyse ekran extra\'sız açılır');
  });

  testWidgets('tur bitince "Tur tamam · Özeti gör" Oyunlar sayfasına götürür', (t) async {
    final [first, second, last] = bare;
    await finish(t, first);
    await finish(t, second);
    await pumpGame(t, last);
    expect(find.textContaining('Sıradaki'), findsNothing);
    expect(find.byType(AppButton), findsNothing);

    await finish(t, last);
    await t.pump();
    expect(find.text('Tur tamam · Özeti gör'), findsOneWidget);
    expect(t.widget<AppButton>(find.byType(AppButton)).icon, AppIcons.trophy);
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
