import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_generator.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_puzzle.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/view/word_search_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/view_model/word_search_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

void main() {
  late _Repo repo;
  late CacheStore store;
  late UiPrefsController prefs;
  final now = DateTime(2026, 12, 17, 10);

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    // Tanıtım görülmüş sayılır (yoksa alt sayfa oyunu örter).
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.wordSearch): true});
    store = await CacheStore.create();
    prefs = UiPrefsController(store);
    repo = _Repo();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    await sl.reset();
    sl
      ..registerSingleton<CacheStore>(store)
      ..registerSingleton<GamesRepository>(repo);
  });

  tearDown(() => sl.reset());

  Future<void> pumpView(
    WidgetTester t, {
    double scale = 1,
    bool dark = false,
    bool reduceMotion = false,
    String locale = 'tr',
    Size size = const Size(360, 760),
  }) async {
    t.view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: Locale(locale),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduceMotion),
            child: child!,
          ),
          home: WordSearchView(
            game: const Game(id: GameIds.wordSearch, title: 'Kelime Avı', kind: GameKind.wordSearch),
            repository: repo,
            store: store,
            clock: () => now,
            hintDuration: const Duration(milliseconds: 500),
          ),
        ),
      ),
    );
    await t.pump();
  }

  HuntPuzzle today([String lang = 'tr']) => HuntGenerator.forDay(dayNumberOf(now), lang);
  String cellLabel(HuntPuzzle p, HuntCell c) => 'Satır ${c.row + 1}, sütun ${c.col + 1}, ${p.letterAt(c)}';
  Offset centerOf(WidgetTester t, HuntPuzzle p, HuntCell c) => t.getCenter(find.bySemanticsLabel(cellLabel(p, c)));

  Future<void> drag(WidgetTester t, HuntPuzzle p, HuntCell from, HuntCell to) async {
    final a = centerOf(t, p, from);
    await t.dragFrom(a, centerOf(t, p, to) - a);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('açılır: tema, 0/7, ızgara ve aranan kelimeler; sürükleyerek bir kelime bulunur', (t) async {
    final p = today();
    await pumpView(t);
    expect(find.text('GÜNÜN TEMASI'), findsOneWidget);
    expect(find.text('0/7 bulundu'), findsOneWidget);
    expect(find.bySemanticsLabel('Harf ızgarası, 8 satır, 8 sütun'), findsOneWidget);
    for (final x in p.placements) {
      expect(find.bySemanticsLabel('${x.word}, aranıyor'), findsOneWidget);
    }

    final w = p.placements.first;
    await drag(t, p, w.start, w.end);
    expect(find.text('1/7 bulundu'), findsOneWidget);
    expect(find.bySemanticsLabel('${w.word}, bulundu'), findsOneWidget);
    expect(find.bySemanticsLabel('${cellLabel(p, w.start)}, bulunan kelimede'), findsOneWidget);
    verifyNever(() => repo.finish(any(), any()));
    expect(t.takeException(), isNull);
  });

  testWidgets('ilk ve son harfe dokunarak, ekran okuyucuyla da seçilir; yanlış seçim sayılmaz', (t) async {
    final p = today();
    await pumpView(t);
    final a = p.placements[0];
    await t.tap(find.bySemanticsLabel(cellLabel(p, a.start)));
    await t.pump();
    await t.tap(find.bySemanticsLabel(cellLabel(p, a.end)));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('1/7 bulundu'), findsOneWidget);

    // Ekran okuyucu: hücre düğmesinin dokunma eylemi.
    final b = p.placements[1];
    t.semantics.tap(find.semantics.byLabel(cellLabel(p, b.start)));
    await t.pump();
    t.semantics.tap(find.semantics.byLabel(cellLabel(p, b.end)));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('2/7 bulundu'), findsOneWidget);

    // Hiçbir kelime olmayan düz çizgi: sallanır, sayaç değişmez.
    for (var r = 0; r < p.size; r++) {
      final x = HuntCell(r, 0);
      final y = HuntCell(r, 2);
      if (p.placements.any((q) => q.matches(x, y))) continue;
      await drag(t, p, x, y);
      break;
    }
    expect(find.text('2/7 bulundu'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('İpucu: bir kelimenin ilk harfi kısa süre vurgulanır', (t) async {
    final p = today();
    await pumpView(t);
    await t.tap(find.text('İpucu'));
    await t.pump();
    final first = p.placements.first.start;
    expect(find.bySemanticsLabel('${cellLabel(p, first)}, ipucu'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.bySemanticsLabel('${cellLabel(p, first)}, ipucu'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('hepsi bulununca sonuç paneli; sonuç bir kez gönderilir', (t) async {
    final p = today();
    await pumpView(t, reduceMotion: true);
    for (final x in p.placements) {
      await drag(t, p, x.start, x.end);
    }
    await t.pump(GameScaffold.switchDuration);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Tebrikler!'), findsOneWidget);
    expect(find.textContaining('temasının 7 kelimesini de buldun'), findsOneWidget);
    verify(() => repo.finish(GameIds.wordSearch, any())).called(1);
    expect(t.takeException(), isNull);
  });

  testWidgets('360 px, yazı 2 kat, koyu tema ve İngilizce: taşma yok', (t) async {
    await pumpView(t, scale: 2, dark: true, size: const Size(360, 640));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await pumpView(t, scale: 2, locale: 'en', size: const Size(360, 640));
    expect(find.text('0/7 found'), findsOneWidget);
    final en = today('en');
    expect(find.bySemanticsLabel('${en.placements.first.word}, not found yet'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  group('"doğru" şartı: İpucu altındaki satır ve sonuç notu', () {
    /// Kelime Avı'nın (ve Günün Kelimesi'nin) olduğu tur; puan kuralı var ki tur kartı "kaçtı"yı yazsın.
    Future<DailyTourController> registerTour() async {
      final tour = DailyTourController(store, clock: () => now);
      await tour.load(const [Game(id: GameIds.wordSearch, title: 'Av'), Game(id: GameIds.dailyWord, title: 'Kelime')]);
      tour.rules = const TourRewardRules(daily: TourRewardRule(amount: 15));
      sl.registerSingleton<DailyTourController>(tour);
      return tour;
    }

    // Bitmiş gün: 3 ipucuyla, şart 2 ipucu.
    Future<void> seedFinished({int hints = 3}) => store.writeJson('${WordSearchViewModel.storagePrefixValue}${dayKeyOf(now)}', {
      'v': 1,
      'lang': 'tr',
      'found': [for (final p in today().placements) p.word],
      'hints': hints,
      'misses': 0,
      'elapsedMs': 90000,
      'threshold': 2,
      'result': const GameScoreResult().toJson(),
    });

    Future<void> tapHint(WidgetTester t) async {
      await t.tap(find.text('İpucu'));
      await t.pump();
    }

    testWidgets('turda: güvenli ipucu sayısı azalır, hak bitince ve aşılınca satır bunu söyler', (t) async {
      await registerTour();
      await pumpView(t);
      expect(find.text('2 ipucu tur için güvenli'), findsOneWidget);
      await tapHint(t);
      expect(find.text('1 ipucu tur için güvenli'), findsOneWidget);
      await tapHint(t);
      expect(find.text('İpucu alırsan tur için doğru sayılmaz'), findsOneWidget);
      expect(t.widget<GameRuleHint>(find.byType(GameRuleHint)).exceeded, isFalse);
      await tapHint(t);
      expect(find.text('Tur için ipucu sınırını geçtin; bulmacayı yine bitirebilirsin.'), findsOneWidget);
      expect(t.widget<GameRuleHint>(find.byType(GameRuleHint)).exceeded, isTrue);
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });

    testWidgets('turda değilse satır yok; panel eşiği satıra gelir', (t) async {
      await pumpView(t);
      expect(find.byType(GameRuleHint), findsNothing);

      await t.pumpWidget(const SizedBox());
      sl.registerSingleton<GameSettingsController>(
        GameSettingsController()..settings = GameSettings.of([const GameSetting(gameId: GameIds.wordSearch, threshold: 0)]),
      );
      await registerTour();
      await pumpView(t);
      expect(find.text('İpucu alırsan tur için doğru sayılmaz'), findsOneWidget);
    });

    testWidgets('turda: şart aşılıp biten bulmaca kutlanır, altında tur notu; tur kartı da "kaçtı" der', (t) async {
      final tour = await registerTour();
      await tour.markFinished(GameIds.wordSearch, const GameFinish(sessionId: 'w', durationMs: 1, success: false));
      await seedFinished();
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(find.text('Tamamladın! Günün Turu için en çok 2 ipucu gerekiyordu, 3 kullandın.'), findsOneWidget);
      expect(find.textContaining('kaçtı'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('turda değil: not turdan söz etmez; şart tuttuysa not yok', (t) async {
      await seedFinished();
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Tamamladın! Doğru sayılması için en çok 2 ipucu gerekiyordu, 3 kullandın.'), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      await seedFinished(hints: 2);
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(find.byType(GameThresholdNote), findsNothing);
    });

    testWidgets('320 px, yazı 2.0: satır ve not taşmaz (tr, en)', (t) async {
      await registerTour();
      await pumpView(t, scale: 2, size: const Size(320, 568));
      expect(find.byType(GameRuleHint), findsOneWidget);
      expect(t.takeException(), isNull);

      await t.pumpWidget(const SizedBox());
      await seedFinished();
      await pumpView(t, scale: 2, size: const Size(320, 568), locale: 'en');
      await t.pump(AppDurations.countUp);
      expect(find.text('Done! The Daily Tour allowed at most 2 hints; you used 3.'), findsOneWidget);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  });
}
