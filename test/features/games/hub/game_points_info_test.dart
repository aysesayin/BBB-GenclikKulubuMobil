import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_games_service.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_goal_text.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_day_card.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_points_info.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Nasıl puan alırım?": her oyunun puan koşulu yazılır, tutar ve hedef panelden gelir; altı dilde ve büyük yazıda sığar.
/// Aynı koşul oyunun "Nasıl oynanır?" sayfasında da durur.
void main() {
  final games = Json.list((jsonDecode(File('assets/mock/games.json').readAsStringSync()) as Map<String, dynamic>)['data'], Game.fromJson);
  final tr = lookupAppLocalizations(const Locale('tr'));

  Future<void> pump(WidgetTester t, void Function(BuildContext) open, {String locale = 'tr', double scale = 1, double width = 390}) async {
    t.view
      ..physicalSize = Size(width, 700) * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(onPressed: () => open(c), child: const Text('aç')),
          ),
        ),
      ),
    );
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
  }

  void openInfo(BuildContext c, {Iterable<Game>? of, int? Function(String)? thresholdOf, bool Function(Game)? earned}) =>
      unawaited(GamePointsInfo.show(c, games: of ?? games, thresholdOf: thresholdOf, earnedToday: earned ?? (_) => false));

  test('oyunların varsayılan puan koşulları', () {
    final texts = {for (final g in games) g.id: gameGoalText(tr, g.id, GameSettings.none.thresholdOf(g.id))};
    expect(texts, {
      GameIds.dailyWord: 'Kelimeyi en çok 6 tahminde bul',
      GameIds.whereIsIt: '3 fotoğrafta toplam en az 1.200 puan yap',
      GameIds.puzzle: 'Fotoğrafı 5 dk içinde tamamla',
      GameIds.groups: '4 grubu en çok 3 hatayla bul',
      GameIds.older: 'Art arda en az 3 doğru yap',
      GameIds.wordSearch: 'Bütün kelimeleri en çok 2 ipucuyla bul',
      GameIds.target: 'Hedef sayıya en çok 3 uzaklıkta bitir',
      GameIds.sudoku: 'En çok 3 hatayla çöz',
      GameIds.speedTap: 'En çok 45 saniyede bitir',
      GameIds.mathSprint: 'En az 12 doğru yap',
      GameIds.merge2048: '256 karosunu yap',
      GameIds.chess: 'Telefonu yen. İki kişilik oyun puan vermez.',
      GameIds.memory: 'En çok 12 hamlede bitir',
    });
    expect(LiveGamesService.whereRoundCount, 3, reason: 'Nerede Bu? koşulu 3 fotoğraf yazar');
  });

  test('panelin uç değerleri: hatasız, ipucusuz, süresiz, tam hedef', () {
    expect(gameGoalText(tr, GameIds.dailyWord, 1), 'Kelimeyi ilk tahminde bul');
    expect(gameGoalText(tr, GameIds.puzzle, 0), 'Fotoğrafı tamamla');
    expect(gameGoalText(tr, GameIds.groups, 0), '4 grubu hatasız bul');
    expect(gameGoalText(tr, GameIds.older, 1), 'En az 1 doğru yap');
    expect(gameGoalText(tr, GameIds.wordSearch, 0), 'Bütün kelimeleri ipucusuz bul');
    expect(gameGoalText(tr, GameIds.target, 0), 'Hedef sayıyı tam bul');
    expect(gameGoalText(tr, GameIds.sudoku, 0), 'Hatasız çöz');
    expect(gameGoalText(tr, 'game-baska', null), isNull);
  });

  testWidgets('kurallar, iki grup ve 13 oyunun koşulu; panelin hedefi ve tutarı; "Anladım" kapatır', (t) async {
    final list = [for (final g in games) g.id == GameIds.sudoku ? g.copyWith(reward: 20) : g];
    final settings = GameSettings.of(const [GameSetting(gameId: GameIds.mathSprint, threshold: 20)]);
    await pump(t, (c) => openInfo(c, of: list, thresholdOf: settings.thresholdOf, earned: (g) => g.id == GameIds.dailyWord));
    for (final s in [tr.gameInfoTitle, tr.gameInfoEarn, tr.gameInfoOnce, tr.gameInfoRepeat, tr.gameHubDaily, tr.gameHubUnlimited]) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('En az 20 doğru yap'), findsOneWidget);
    expect(find.text('+20'), findsOneWidget);
    // Puanı alınan oyunda tutar yerine onay.
    expect(find.text('+5'), findsNWidgets(11));
    expect(find.bySemanticsLabel(RegExp('^Günün Kelimesi, Kelimeyi en çok 6 tahminde bul, .*Bugün alındı')), findsOneWidget);
    await t.tap(find.text(tr.gameFrameGotIt));
    await t.pumpAndSettle();
    expect(find.text(tr.gameInfoTitle), findsNothing);
  });

  testWidgets('puansız oyun ve boş grup yazılmaz', (t) async {
    await pump(t, (c) => openInfo(c, of: [for (final g in games) g.id == GameIds.chess ? g : g.copyWith(reward: 0)]));
    expect(find.text(tr.gameHubDaily), findsNothing);
    expect(find.text(tr.gameHubUnlimited), findsOneWidget);
    expect(find.text('+5'), findsOneWidget);
  });

  testWidgets('altı dilde, dar ekranda ve büyük yazıda sığar', (t) async {
    for (final locale in ['tr', 'en', 'de', 'ar', 'ru', 'zh']) {
      for (final scale in [1.0, 2.0]) {
        await pump(t, openInfo, locale: locale, scale: scale, width: 320);
        expect(t.takeException(), isNull, reason: '$locale $scale');
        await t.drag(find.byType(SingleChildScrollView), const Offset(0, -4000));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$locale $scale');
      }
    }
  });

  testWidgets('puan kartındaki düğme açar (üyede ve misafirde)', (t) async {
    var taps = 0;
    for (final signIn in [null, () {}]) {
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: GameDayCard(totals: (earned: 0, total: 13, points: 0, maxPoints: 65), onSignIn: signIn, onInfo: () => taps++),
          ),
        ),
      );
      expect(t.getSize(find.ancestor(of: find.text(tr.gameInfoTitle), matching: find.byType(Pressable))).height, greaterThanOrEqualTo(44));
      await t.tap(find.text(tr.gameInfoTitle));
      await t.pumpAndSettle();
    }
    expect(taps, 2);
  });

  group('oyunun "Nasıl oynanır?" sayfası', () {
    const steps = [GameIntroStep(icon: AppIcons.grid, text: 'adım')];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await sl.reset();
      final day = GameDayController(CacheStore(await SharedPreferences.getInstance()));
      await day.load([for (final g in games) g.id == GameIds.sudoku ? g.copyWith(reward: 0) : g]);
      sl
        ..registerSingleton<GameDayController>(day)
        ..registerSingleton<GameSettingsController>(
          GameSettingsController()..settings = GameSettings.of(const [GameSetting(gameId: GameIds.groups, threshold: 1)]),
        );
    });
    tearDown(() => sl.reset());

    testWidgets('puan koşulu ve tutar panelden', (t) async {
      await pump(t, (c) => unawaited(GameIntro.show(c, title: 'Dörtlü Bul', steps: steps, gameId: GameIds.groups)));
      expect(find.text(tr.gameGoalLabel), findsOneWidget);
      expect(find.text('4 grubu en çok 1 hatayla bul'), findsOneWidget);
      expect(find.text('+5 BUAN'), findsOneWidget);
    });

    testWidgets('puansız oyunda koşul yok', (t) async {
      await pump(t, (c) => unawaited(GameIntro.show(c, title: 'Mini Sudoku', steps: steps, gameId: GameIds.sudoku)));
      expect(find.text('adım'), findsOneWidget);
      expect(find.byType(GameGoalLine), findsNothing);
    });
  });
}
