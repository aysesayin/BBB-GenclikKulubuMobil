import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/navigator_keys.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/view/games_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_cards.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_next_button.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_day_card.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/memory_game_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Oyun listesi: oyundan dönünce hak/puan tazelenir; hak bittiyse yenilenme anı kartta.
void main() {
  late _Repo repo;
  const word = Game(id: GameIds.dailyWord, title: 'Günün Kelimesi', kind: GameKind.dailyWord, reward: 100, playsPerDay: 1, playsLeft: 1);

  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });

  setUp(() async {
    repo = _Repo();
    when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
    await sl.reset();
    sl.registerSingleton<GamesRepository>(repo);
  });

  tearDown(() => sl.reset());

  testWidgets('oyundan dönünce liste yenilenir: kartta puan yerine "Bugün alındı" yazar, sonraki açılışa güncel oyun gider', (t) async {
    SharedPreferences.setMockInitialValues({});
    sl.registerSingleton<GameDayController>(GameDayController(await CacheStore.create()));
    final n = DateTime.now();
    final tomorrow = DateTime(n.year, n.month, n.day + 1);
    var played = false;
    when(() => repo.games()).thenAnswer((_) async => Success([if (played) word.copyWith(playsLeft: 0, nextAvailableAt: tomorrow) else word]));
    final extras = <Object?>[];
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const GamesView()),
        GoRoute(
          path: GameRoutes.dailyWord,
          builder: (c, s) {
            extras.add(s.extra);
            return Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    played = true;
                    c.pop();
                  },
                  child: const Text('bitti'),
                ),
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
    await t.pumpAndSettle();
    expect(find.textContaining('+100'), findsOneWidget);
    expect(find.text('Bugün alındı'), findsNothing);

    await t.tap(find.text('Günün Kelimesi'));
    await t.pumpAndSettle();
    await t.tap(find.text('bitti'));
    await t.pumpAndSettle();

    verify(() => repo.games()).called(2);
    expect(find.text('Bugün alındı'), findsOneWidget);
    expect(find.textContaining('+100'), findsNothing);

    await t.tap(find.text('Günün Kelimesi'));
    await t.pumpAndSettle();
    expect((extras.last! as Game).playsLeft, 0, reason: 'eski Game extra olarak gitmez');
  });

  group('Hafıza Kartları', () {
    const memory = Game(id: GameIds.memory, title: 'Hafıza Kartları', kind: GameKind.memory);

    setUp(() async {
      SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.memory): true});
      sl.registerSingleton<CacheStore>(await CacheStore.create());
      when(() => repo.games()).thenAnswer((_) async => const Success([memory]));
    });

    testWidgets('kartına dokununca uygulamanın kendi rotasıyla tam sayfa açılır (alt sayfa değil); dönünce liste yenilenir', (t) async {
      final router = GoRouter(
        navigatorKey: rootNavigatorKey,
        routes: [GoRoute(path: '/', builder: (_, _) => const GamesView()), ...gamesRootRoutes],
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
      await t.pumpAndSettle();

      await t.tap(find.text('Hafıza Kartları'));
      await t.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation, GameRoutes.memory);
      expect(find.byType(MemoryGameView), findsOneWidget);
      expect(find.byType(GameScaffold), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(t.widget<MemoryGameView>(find.byType(MemoryGameView)).game, memory, reason: 'oyun extra ile gider');

      router.pop();
      await t.pumpAndSettle();
      expect(find.byType(MemoryGameView), findsNothing);
      verify(() => repo.games()).called(2);
    });

    test('rota: Hafıza kimliğinin kendi tam sayfa yolu var', () {
      expect(GameRoutes.of(GameIds.memory), GameRoutes.memory);
      expect(gamesRootRoutes.whereType<GoRoute>().map((r) => r.path), contains(GameRoutes.memory));
    });
  });

  group('günün puanları', () {
    late GameDayController day;
    final now = DateTime(2026, 12, 30, 10);
    Game paid(String id, String title, GameKind kind) => Game(id: id, title: title, kind: kind, reward: 5, playsPerDay: 1, playsLeft: 1);
    final catalog = [
      paid(GameIds.dailyWord, 'Günün Kelimesi', GameKind.dailyWord),
      paid(GameIds.puzzle, 'Bursa Yapbozu', GameKind.puzzle),
      paid(GameIds.groups, 'Dörtlü Bul', GameKind.groups),
      paid(GameIds.memory, 'Hafıza Kartları', GameKind.memory),
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      day = GameDayController(await CacheStore.create(), clock: () => now);
      sl.registerSingleton<GameDayController>(day);
      when(() => repo.games()).thenAnswer((_) async => Success(catalog));
    });

    Future<void> earn(WidgetTester t, String id) => t.runAsync(() async {
      await day.markFinished(id, GameFinish(sessionId: id, durationMs: 1));
      await day.markClaimed(id);
    });

    // Sayfanın tamamı çizilsin (liste tembel kurulur): uzun ekran.
    Future<void> pumpGames(WidgetTester t, {String locale = 'tr', ThemeData? theme, double scale = 1, Size size = const Size(400, 2400)}) async {
      t.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const GamesView()),
          for (final g in catalog)
            GoRoute(
              path: GameRoutes.of(g.id) ?? GameRoutes.memory,
              builder: (c, s) => _FakeGame(id: g.id, day: day),
            ),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        MaterialApp.router(
          theme: theme ?? AppTheme.light,
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: child!,
          ),
          routerConfig: router,
        ),
      );
      await t.pumpAndSettle();
    }

    Finder card(String id) => find.byWidgetPredicate((w) => w is GameCard && w.game.id == id);
    Finder on(String id, String text) => find.descendant(of: card(id), matching: find.textContaining(text));

    testWidgets('özet kartı ızgaranın üstünde: 0/4, 0/20 BUAN; her kartta +5', (t) async {
      await pumpGames(t);
      expect(find.byType(GameDayCard), findsOneWidget);
      expect(find.text('0/4 oyundan puan aldın'), findsOneWidget);
      expect(find.text('0/20 BUAN'), findsOneWidget);
      for (final g in catalog) {
        expect(on(g.id, '+5'), findsOneWidget, reason: g.id);
      }
      expect(t.getRect(find.byType(GameDayCard)).bottom, lessThan(t.getRect(card(GameIds.dailyWord)).top));
      expect(find.textContaining('Günün Turu'), findsNothing);
    });

    testWidgets('puanı alınan oyun: kartında "Bugün alındı", özet ilerler; kaybedilen "Bugün oynandı"', (t) async {
      await pumpGames(t);
      await earn(t, GameIds.memory);
      await t.runAsync(() => day.markFinished(GameIds.puzzle, const GameFinish(sessionId: 'p', durationMs: 1, success: false)));
      await t.pumpAndSettle();
      expect(find.text('1/4 oyundan puan aldın'), findsOneWidget);
      expect(find.text('5/20 BUAN'), findsOneWidget);
      expect(on(GameIds.memory, 'Bugün alındı'), findsOneWidget);
      expect(on(GameIds.memory, '+5'), findsNothing);
      expect(on(GameIds.puzzle, 'Bugün oynandı'), findsOneWidget);
      expect(on(GameIds.puzzle, '+5'), findsNothing, reason: 'bugünkü bulmaca kaybedildi');
      expect(on(GameIds.groups, '+5'), findsOneWidget);
    });

    testWidgets('hepsi alınınca kutlama metni', (t) async {
      for (final g in catalog) {
        await earn(t, g.id);
      }
      await pumpGames(t);
      expect(find.text('Hepsi tamam!'), findsOneWidget);
      expect(find.text('20/20 BUAN'), findsOneWidget);
    });

    testWidgets('oyun bitince sıradaki puanlı oyuna geçilir, sayfaya dönünce liste tazelenir', (t) async {
      await pumpGames(t);
      await t.tap(card(GameIds.dailyWord));
      await t.pumpAndSettle();
      await t.tap(find.text('kazan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sıradaki: Bursa Yapbozu'));
      await t.pumpAndSettle();
      expect(find.text('oyun:${GameIds.puzzle}'), findsOneWidget);
      await t.tap(find.text('geri'));
      await t.pumpAndSettle();
      verify(() => repo.games()).called(2);
      expect(find.text('1/4 oyundan puan aldın'), findsOneWidget);
    });

    testWidgets('panelde puanlı oyun yoksa ya da günlük kayıt yoksa özet kartı yok, bütün oyunlar listede', (t) async {
      when(() => repo.games()).thenAnswer((_) async => Success([for (final g in catalog) g.copyWith(reward: 0, playsPerDay: null)]));
      await pumpGames(t);
      expect(find.byType(GameDayCard), findsNothing);
      expect(find.textContaining('BUAN'), findsNothing);
      expect(find.byType(GameCard), findsNWidgets(4));

      await t.pumpWidget(const SizedBox());
      await sl.unregister<GameDayController>();
      when(() => repo.games()).thenAnswer((_) async => Success(catalog));
      await pumpGames(t);
      expect(find.byType(GameDayCard), findsNothing);
      expect(find.byType(GameCard), findsNWidgets(4));
    });

    // 320 px, sayfa kenar boşluğu 20: özet ve oyun kartları en büyük yazıda, iki dilde, açık/koyu temada sığar.
    for (final locale in ['tr', 'en']) {
      for (final dark in [false, true]) {
        testWidgets('320 px, $locale, yazı 2.0, ${dark ? 'koyu' : 'açık'}: taşma yok (boş, yarım ve biten gün)', (t) async {
          when(() => repo.tournament()).thenAnswer(
            (_) async => Success(Tournament(id: 't', title: 'Bursa Bilgi Turnuvası', gameId: GameIds.quiz, totalPrize: 5000, endsAt: DateTime(2027, 1, 3), rank: 37, participants: 1284)),
          );
          await pumpGames(t, locale: locale, theme: dark ? AppTheme.dark : AppTheme.light, scale: 2, size: const Size(320, 4000));
          expect(t.takeException(), isNull);
          expect(t.getRect(find.byType(GameDayCard)).width, 280);

          await earn(t, GameIds.memory);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          for (final g in catalog) {
            await earn(t, g.id);
          }
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(find.byType(TournamentCard), findsOneWidget);
          for (final r in [
            t.getRect(find.byType(GameDayCard)),
            for (final e in find.byType(GameCard).evaluate()) t.getRect(find.byWidget(e.widget)),
          ]) {
            expect(r.right, lessThanOrEqualTo(300));
          }
        });
      }
    }
  });

  group('Oyun merkezi: süzgeç, rekor, Yeni', () {
    late GameDayController day;
    late GameRecords records;
    final now = DateTime(2026, 12, 16, 10);
    const full = [
      word,
      Game(id: GameIds.whereIsIt, title: 'Nerede Bu?', kind: GameKind.whereIsIt),
      Game(id: GameIds.puzzle, title: 'Bursa Yapbozu', kind: GameKind.puzzle),
      Game(id: GameIds.groups, title: 'Dörtlü Bul', kind: GameKind.groups),
      Game(id: GameIds.older, title: 'Hangisi Daha Eski?', kind: GameKind.older),
      Game(id: GameIds.wordSearch, title: 'Kelime Avı', kind: GameKind.wordSearch),
      Game(id: GameIds.target, title: 'Hedef Sayı', kind: GameKind.target),
      Game(id: GameIds.sudoku, title: 'Mini Sudoku', kind: GameKind.sudoku),
      Game(id: GameIds.speedTap, title: 'Hızlı Parmak', kind: GameKind.speedTap),
      Game(id: GameIds.mathSprint, title: 'Hızlı Hesap', kind: GameKind.mathSprint),
      Game(id: GameIds.memory, title: 'Hafıza Kartları', kind: GameKind.memory),
      Game(id: GameIds.merge2048, title: '2048', kind: GameKind.merge2048),
      Game(id: GameIds.chess, title: 'Satranç', kind: GameKind.chess),
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final store = await CacheStore.create();
      day = GameDayController(store, clock: () => now);
      records = GameRecords(store);
      sl
        ..registerSingleton<CacheStore>(store)
        ..registerSingleton<GameDayController>(day)
        ..registerSingleton<GameRecords>(records);
      when(() => repo.games()).thenAnswer((_) async => const Success(full));
    });

    Future<void> pumpHub(WidgetTester t) async {
      t.view
        ..physicalSize = const Size(400, 3200) * 3
        ..devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const GamesView()),
          for (final id in [...GameDayController.dailyGames, GameIds.speedTap, GameIds.mathSprint])
            GoRoute(path: GameRoutes.of(id)!, builder: (c, s) => _FakeGame(id: id, day: day)),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: child!),
          routerConfig: router,
        ),
      );
      await t.pumpAndSettle();
    }

    List<String> grid(WidgetTester t) => [for (final c in t.widgetList<GameCard>(find.byType(GameCard))) c.game.id];

    Future<void> select(WidgetTester t, String label) async {
      final pill = find.widgetWithText(FilterPill, label);
      await t.ensureVisible(pill);
      await t.pumpAndSettle();
      await t.tap(pill);
      await t.pumpAndSettle();
    }

    testWidgets('kategori süzgeci: Tümü · Kelime · Zekâ · Hız · Bursa', (t) async {
      await pumpHub(t);
      final all = [for (final g in full) g.id];
      expect(grid(t), all);
      expect(t.widget<FilterPill>(find.widgetWithText(FilterPill, 'Tümü')).selected, isTrue);

      await select(t, 'Kelime');
      expect(grid(t), [GameIds.dailyWord, GameIds.groups, GameIds.wordSearch]);
      expect(t.widget<FilterPill>(find.widgetWithText(FilterPill, 'Kelime')).selected, isTrue);
      await select(t, 'Zekâ');
      expect(grid(t), [GameIds.target, GameIds.sudoku, GameIds.merge2048, GameIds.chess]);
      await select(t, 'Hız');
      expect(grid(t), [GameIds.speedTap, GameIds.mathSprint]);
      await select(t, 'Bursa');
      expect(grid(t), [GameIds.whereIsIt, GameIds.puzzle, GameIds.older, GameIds.memory]);
      await select(t, 'Tümü');
      expect(grid(t), all);
    });

    testWidgets('rekor kartta ve özette; rekor değişince kart hemen güncellenir', (t) async {
      await t.runAsync(() async {
        await records.submit(GameIds.speedTap, 18420, lowerIsBetter: true);
        await records.submit(GameIds.mathSprint, 32);
      });
      await pumpHub(t);
      expect(find.text('En iyi 18,42 sn'), findsOneWidget);
      expect(find.text('Rekor 32 doğru'), findsOneWidget);
      expect(find.text('2 rekor'), findsOneWidget);
      expect(find.text('Bugün 2 oyun'), findsOneWidget);

      await t.runAsync(() => records.submit(GameIds.speedTap, 15004, lowerIsBetter: true));
      await t.pump();
      expect(find.text('En iyi 15,00 sn'), findsOneWidget);
    });

    testWidgets('"Yeni" rozeti hiç oynanmamış yeni oyunlarda; açılınca kalkar', (t) async {
      await t.runAsync(() => records.submit(GameIds.speedTap, 18420, lowerIsBetter: true));
      await pumpHub(t);
      String? newOn(Element e) => (e.widget as GameCard).isNew ? (e.widget as GameCard).game.id : null;
      List<String> fresh() => [for (final e in find.byType(GameCard).evaluate()) ?newOn(e)];
      // Hızlı Parmak oynandı.
      expect(fresh(), [GameIds.wordSearch, GameIds.target, GameIds.sudoku, GameIds.mathSprint, GameIds.merge2048, GameIds.chess]);
      expect(find.text('YENİ'), findsNWidgets(6));

      await t.tap(find.text('Hedef Sayı'));
      await t.pumpAndSettle();
      expect(find.text('oyun:${GameIds.target}'), findsOneWidget);
      await t.tap(find.text('geri'));
      await t.pumpAndSettle();
      expect(fresh(), [GameIds.wordSearch, GameIds.sudoku, GameIds.mathSprint, GameIds.merge2048, GameIds.chess], reason: 'açılan oyun bitmese de yeni değil');
    });
  });

  group('yenilenme metni', () {
    final l = lookupAppLocalizations(const Locale('tr'));
    final now = DateTime(2026, 12, 7, 10);
    final empty = word.copyWith(playsLeft: 0);

    test('bugün → saat, sonraki günler → gün; hak varken, puansız/sınırsızda ya da an geçmişse yok', () {
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 7, 21)), now: now), 'Yeni hak: 21:00');
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 8)), now: now), 'Yeni hak: yarın');
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 10, 9)), now: now), 'Yeni hak: 3 gün sonra');
      final at = DateTime(2026, 12, 8);
      expect(gameNextPlayText(l, empty, now: now), isNull);
      expect(gameNextPlayText(l, word.copyWith(nextAvailableAt: at), now: now), isNull, reason: 'hak var');
      expect(gameNextPlayText(l, empty.copyWith(reward: 0, nextAvailableAt: at), now: now), isNull, reason: 'puansız');
      expect(gameNextPlayText(l, empty.copyWith(playsPerDay: null, nextAvailableAt: at), now: now), isNull, reason: 'sınırsız');
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 7, 9)), now: now), isNull, reason: 'geçmiş');
    });

    test('hak satırı görevin dönemini söyler: bugün, bu hafta, bu ay; takvime oturmayanda dönemsiz', () {
      expect(l.gamePlaysLeft(1, 1, GamePeriod.day.name), 'Bugün 1/1 hak');
      expect(l.gamePlaysLeft(0, 1, GamePeriod.week.name), 'Bu hafta 0/1 hak');
      expect(l.gamePlaysLeft(2, 4, GamePeriod.month.name), 'Bu ay 2/4 hak');
      expect(l.gamePlaysLeft(1, 1, GamePeriod.other.name), '1/1 hak');
      final en = lookupAppLocalizations(const Locale('en'));
      expect(en.gamePlaysLeft(0, 1, GamePeriod.week.name), '0/1 plays this week');
    });
  });
}

/// Sahte oyun ekranı: kazanınca puan alınır; altında sonuç panelindeki gibi "Sıradaki" düğmesi.
class _FakeGame extends StatelessWidget {
  const _FakeGame({required this.id, required this.day});

  final String id;
  final GameDayController day;

  Future<void> _win() async {
    await day.markFinished(id, GameFinish(sessionId: id, durationMs: 1));
    await day.markClaimed(id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      children: [
        Text('oyun:$id'),
        TextButton(onPressed: _win, child: const Text('kazan')),
        TextButton(onPressed: () => context.pop(), child: const Text('geri')),
        GameNextButton(gameId: id),
      ],
    ),
  );
}

