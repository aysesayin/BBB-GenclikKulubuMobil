import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/navigator_keys.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/view/groups_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Panelden kapatılan oyun (karar 17 Ara): oyun yolu açılırsa ekran yerine "şu an kapalı" ve Oyunlar'a dönüş.
void main() {
  setUp(() => sl.reset());
  tearDown(() => sl.reset());

  GameSettingsController controllerWith(List<GameSetting> items) => GameSettingsController()..settings = GameSettings.of(items);

  Widget app({required Widget home, double scale = 1}) => MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('tr'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: home,
  );

  testWidgets('kapalı oyunun yolu: oyun ekranı yerine "şu an kapalı"; düğme Oyunlar\'a götürür', (t) async {
    sl.registerSingleton<GameSettingsController>(controllerWith(const [GameSetting(gameId: GameIds.groups, enabled: false)]));
    final router = GoRouter(
      navigatorKey: rootNavigatorKey,
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('başlangıç'))),
        GoRoute(path: Routes.games, builder: (_, _) => const Scaffold(body: Text('Oyunlar listesi'))),
        ...gamesRootRoutes,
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
    await t.pump();

    router.push(GameRoutes.groups);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(GroupsView), findsNothing);
    expect(find.text('Bu oyun şu an kapalı'), findsOneWidget);
    expect(find.text('Dörtlü Bul'), findsOneWidget, reason: 'başlıkta oyunun adı');

    await t.tap(find.text('Oyunlara dön'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(router.routerDelegate.currentConfiguration.uri.path, Routes.games);
    expect(find.text('Oyunlar listesi'), findsOneWidget);
  });

  testWidgets('açık oyun, ayarda olmayan oyun ya da ayar bilinmiyorsa (DI yok) oyun açılır', (t) async {
    const game = Text('oyun ekranı');
    await t.pumpWidget(app(home: const GameClosedGate(gameId: GameIds.groups, child: game)));
    expect(find.text('oyun ekranı'), findsOneWidget, reason: 'controller kayıtlı değil: açık');

    final settings = controllerWith(const [GameSetting(gameId: GameIds.groups, enabled: true, threshold: 1)]);
    await t.pumpWidget(app(home: GameClosedGate(gameId: GameIds.groups, settings: settings, child: game)));
    expect(find.text('oyun ekranı'), findsOneWidget);

    await t.pumpWidget(app(home: GameClosedGate(gameId: GameIds.sudoku, settings: settings, child: game)));
    expect(find.text('oyun ekranı'), findsOneWidget, reason: 'listede olmayan oyun açık');
  });

  testWidgets('karar açılışta bir kez: oyun sürerken ayar kapanırsa oyun kesilmez', (t) async {
    final settings = GameSettingsController();
    late StateSetter rebuild;
    await t.pumpWidget(
      app(
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return GameClosedGate(gameId: GameIds.target, settings: settings, child: const Text('oyun ekranı'));
          },
        ),
      ),
    );
    settings.settings = GameSettings.of(const [GameSetting(gameId: GameIds.target, enabled: false)]);
    rebuild(() {});
    await t.pump();
    expect(find.text('oyun ekranı'), findsOneWidget);
    expect(find.text('Bu oyun şu an kapalı'), findsNothing);
  });

  testWidgets('kapalı ekran dar ekranda 2x yazıda taşmaz', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final settings = controllerWith(const [GameSetting(gameId: GameIds.wordSearch, enabled: false)]);
    await t.pumpWidget(
      app(
        scale: 2,
        home: GameClosedGate(gameId: GameIds.wordSearch, settings: settings, child: const Text('oyun ekranı')),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Bu oyun şu an kapalı'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
