import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_cards.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_grid.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Oyun kartı ve ızgara: rekor / "Yeni" / "Bugün oynandı" / BU'AN; tek dokunulabilir öğe ve okunur etiket; 2 sütun,
/// büyük yazıda tek sütun yatay kart; 360 px'te taşma yok (iki dil, iki tema).
void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });

  const word = Game(
    id: GameIds.dailyWord,
    title: 'w',
    kind: GameKind.dailyWord,
    reward: 100,
    playsPerDay: 1,
    playsLeft: 1,
  );
  const games = [
    word,
    Game(id: GameIds.wordSearch, title: 'ws', kind: GameKind.wordSearch),
    Game(id: GameIds.speedTap, title: 'st', kind: GameKind.speedTap),
    Game(id: GameIds.mathSprint, title: 'ms', kind: GameKind.mathSprint),
    Game(id: GameIds.older, title: 'o', kind: GameKind.older),
    Game(id: GameIds.memory, title: 'm', kind: GameKind.memory),
  ];
  const records = {
    GameIds.speedTap: GameRecord(best: 18420, plays: 2, lowerIsBetter: true),
    GameIds.mathSprint: GameRecord(best: 32, plays: 1),
  };

  Future<List<String>> pumpGrid(
    WidgetTester t, {
    String locale = 'tr',
    double width = 360,
    double scale = 1,
    ThemeData? theme,
    List<String>? taps,
    UiPrefsController? prefs,
  }) async {
    t.view
      ..physicalSize = Size(width, 2400) * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final tapped = taps ?? <String>[];
    final app = MaterialApp(
      theme: theme ?? AppTheme.light,
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            GameGrid(
              games: games,
              cardOf: (g, {required wide, required coverHeight}) => GameCard(
                game: g,
                wide: wide,
                coverHeight: coverHeight,
                record: records[g.id],
                playedToday: g.id == GameIds.dailyWord,
                isNew: g.id == GameIds.wordSearch,
                onTap: () => tapped.add(g.id),
              ),
            ),
          ],
        ),
      ),
    );
    await t.pumpWidget(prefs == null ? app : ChangeNotifierProvider.value(value: prefs, child: app));
    await t.pumpAndSettle();
    return tapped;
  }

  testWidgets('ızgara: 2 sütun, aynı satırda eşit boy; çipler ve rozetler; dokununca oyun', (t) async {
    final taps = await pumpGrid(t);
    final cards = find.byType(GameCard);
    expect(cards, findsNWidgets(6));
    expect(t.widgetList<GameCard>(cards).every((c) => !c.wide), isTrue);
    final a = t.getRect(cards.at(0)), b = t.getRect(cards.at(1));
    expect(a.top, b.top);
    expect(a.height, b.height, reason: 'satırdaki kartlar eşit boy');
    expect(a.width, closeTo((320 - GameGrid.gap) / 2, .01));

    expect(find.text('En iyi 18,42 sn'), findsOneWidget);
    expect(find.text('Rekor 32 doğru'), findsOneWidget);
    expect(find.text('YENİ'), findsOneWidget);
    expect(find.text('Bugün oynandı'), findsOneWidget);
    expect(find.text('Günlük'), findsNWidgets(3));
    expect(find.text('Sınırsız'), findsNWidgets(3));
    expect(find.textContaining('hak'), findsNothing, reason: 'günde bir hak ayrıca yazılmaz');
    expect(find.textContaining('+100'), findsOneWidget);
    expect(find.text('KELİME'), findsNWidgets(2), reason: 'kartın üst satırında kategori');

    await t.tap(find.text('Hızlı Parmak'));
    expect(taps, [GameIds.speedTap]);
  });

  testWidgets('ekran okuyucu: her kart tek düğme; ad, kategori ve durum okunur', (t) async {
    final handle = t.ensureSemantics();
    await pumpGrid(t);
    expect(find.bySemanticsLabel('Hızlı Parmak, Hız, Sınırsız, En iyi 18,42 sn'), findsOneWidget);
    expect(find.bySemanticsLabel('Kelime Avı, Kelime, Günlük, Yeni'), findsOneWidget);
    final node = t.getSemantics(find.bySemanticsLabel(RegExp('^Günün Kelimesi, Kelime, Günlük, Bugün oynandı')));
    expect(node.flagsCollection.isButton, isTrue);
    handle.dispose();
  });

  testWidgets('büyük yazıda tek sütun yatay kart; "Yeni" çiplerde', (t) async {
    await pumpGrid(t, scale: 1.4);
    expect(t.widgetList<GameCard>(find.byType(GameCard)).every((c) => c.wide), isTrue);
    final a = t.getRect(find.byType(GameCard).at(0)), b = t.getRect(find.byType(GameCard).at(1));
    expect(b.top, greaterThan(a.bottom));
    expect(find.text('YENİ'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Kolay Modda tek sütun yatay kart', (t) async {
    SharedPreferences.setMockInitialValues({'pref.easyMode': true});
    final prefs = UiPrefsController(await CacheStore.create());
    await pumpGrid(t, prefs: prefs);
    expect(t.widgetList<GameCard>(find.byType(GameCard)).every((c) => c.wide), isTrue);
  });

  for (final locale in ['tr', 'en']) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.25, 2.0]) {
        testWidgets('360 px, $locale, yazı $scale, ${dark ? 'koyu' : 'açık'}: taşma yok', (t) async {
          await pumpGrid(t, locale: locale, scale: scale, theme: dark ? AppTheme.dark : AppTheme.light);
          expect(t.takeException(), isNull);
          for (final e in find.byType(GameCard).evaluate()) {
            expect(t.getRect(find.byWidget(e.widget)).right, lessThanOrEqualTo(340));
          }
        });
      }
    }
  }

  testWidgets('yatay ekran (640 px): 3 sütun', (t) async {
    await pumpGrid(t, width: 640);
    final rects = [for (var i = 0; i < 3; i++) t.getRect(find.byType(GameCard).at(i))];
    expect(rects.map((r) => r.top).toSet(), hasLength(1));
    expect(t.takeException(), isNull);
  });
}
