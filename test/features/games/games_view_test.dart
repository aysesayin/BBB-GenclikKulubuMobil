import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/navigator_keys.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/view/games_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/daily_tour_card.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_cards.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/memory_game_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_next_button.dart';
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
    when(() => repo.tourRules()).thenAnswer((_) async => const Success(TourRewardRules.none));
    when(() => repo.claimTourIfDue()).thenAnswer((_) async {});
    await sl.reset();
    sl.registerSingleton<GamesRepository>(repo);
  });

  tearDown(() => sl.reset());

  testWidgets('oyundan dönünce liste yenilenir: kart yeni hakkı gösterir, sonraki açılışa güncel oyun gider', (t) async {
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
    expect(find.text('Bugün 1/1 hak'), findsOneWidget);

    await t.tap(find.text('Günün Kelimesi'));
    await t.pumpAndSettle();
    await t.tap(find.text('bitti'));
    await t.pumpAndSettle();

    verify(() => repo.games()).called(2);
    expect(find.text('Bugün 0/1 hak'), findsOneWidget);
    expect(find.text('Yeni hak: yarın'), findsOneWidget);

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

  group('Günün Turu', () {
    late DailyTourController tour;
    // 16 Aralık 2026'nın turu: Bursa Yapbozu, Dörtlü Bul, Hangisi Daha Eski?
    final now = DateTime(2026, 12, 16, 10);
    const catalog = [
      word,
      Game(id: GameIds.whereIsIt, title: 'Nerede Bu?', kind: GameKind.whereIsIt),
      Game(id: GameIds.puzzle, title: 'Bursa Yapbozu', kind: GameKind.puzzle),
      Game(id: GameIds.groups, title: 'Dörtlü Bul', kind: GameKind.groups),
      Game(id: GameIds.older, title: 'Hangisi Daha Eski?', kind: GameKind.older),
      Game(id: GameIds.memory, title: 'Hafıza Kartları', kind: GameKind.memory),
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tour = DailyTourController(await CacheStore.create(), clock: () => now);
      sl.registerSingleton<DailyTourController>(tour);
      when(() => repo.games()).thenAnswer((_) async => const Success(catalog));
    });

    Future<void> finish(WidgetTester t, String id, {bool success = true, String? summary}) =>
        t.runAsync(() => tour.markFinished(id, GameFinish(sessionId: id, durationMs: 1, success: success, summary: summary)));

    // Sayfanın tamamı çizilsin (liste tembel kurulur): uzun ekran. Kutlama konfetisi kapalı ("Hareketi azalt"):
    // pumpAndSettle konfetinin bitmesini beklemesin; kutlamanın istenip istenmediği yine `play`'den okunur.
    Future<void> pumpGames(WidgetTester t, {String locale = 'tr', ThemeData? theme, double scale = 1, Size size = const Size(400, 2400)}) async {
      t.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const GamesView()),
          for (final id in DailyTourController.pool)
            GoRoute(
              path: GameRoutes.of(id)!,
              builder: (c, s) => _FakeGame(id: id, tour: tour),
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

    List<String> otherGames(WidgetTester t) => [for (final c in t.widgetList<GameCard>(find.byType(GameCard))) c.game.id];

    testWidgets('tur kartı: gün, 0/3, ilk adım açık, diğerleri kilitli; "Diğer oyunlar" turdakileri içermez', (t) async {
      await pumpGames(t);
      expect(find.byType(DailyTourCard), findsOneWidget);
      expect(find.text('Günün Turu'), findsOneWidget);
      expect(find.text('16 Aralık'), findsOneWidget);
      expect(find.text('0/3'), findsOneWidget);
      expect(find.text('Tur 0/3'), findsOneWidget, reason: 'özet şeridi');
      expect(find.text('Oyna'), findsOneWidget);
      expect(find.text('Diğer oyunlar'), findsOneWidget);
      expect(otherGames(t), [GameIds.dailyWord, GameIds.whereIsIt, GameIds.memory]);
      for (final name in ['Bursa Yapbozu', 'Dörtlü Bul', 'Hangisi Daha Eski?']) {
        expect(find.descendant(of: find.byType(DailyTourCard), matching: find.text(name)), findsOneWidget);
      }
      expect(find.textContaining('Bilgi'), findsNothing);
      expect(find.textContaining('BUAN'), findsNothing, reason: 'panelde tur kuralı yok: puan sözü yok');
      expect(find.text('Bu hafta 0/7 hatasız gün'), findsOneWidget, reason: 'hafta şeridi kuralsız da görünür');
      // Sıra: tur, diğer oyunlar, turnuva (yok).
      expect(t.getRect(find.byType(DailyTourCard)).bottom, lessThan(t.getRect(find.text('Diğer oyunlar')).top));
    });

    testWidgets('kilitli adıma dokununca kısa mesaj; oyun açılmaz', (t) async {
      await pumpGames(t);
      await t.tap(find.text('Dörtlü Bul'));
      await t.pump();
      expect(find.text('Önce Bursa Yapbozu oyununu bitir'), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.text('oyun:${GameIds.groups}'), findsNothing);
      await t.tap(find.text('Hangisi Daha Eski?'));
      await t.pump();
      expect(find.text('Önce Bursa Yapbozu oyununu bitir'), findsOneWidget, reason: 'sıradaki adımı söyler');
    });

    testWidgets('ilk adım bitince (kayıp da) ikinci adım açılır; özet adımda, liste tazelenir', (t) async {
      await pumpGames(t);
      await t.tap(find.text('Oyna'));
      await t.pumpAndSettle();
      expect(find.text('oyun:${GameIds.puzzle}'), findsOneWidget);
      await t.tap(find.text('kaybet'));
      await t.pumpAndSettle();

      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('Bu sefer olmadı · 1:24'), findsOneWidget);
      verify(() => repo.games()).called(2);
      await t.tap(find.text('Dörtlü Bul'));
      await t.pumpAndSettle();
      expect(find.text('oyun:${GameIds.groups}'), findsOneWidget);
      expect(find.text('Önce Bursa Yapbozu oyununu bitir'), findsNothing);
    });

    testWidgets('derin bağlantıyla bitirilen oyun turda sayılır; turda olmayan günlük oyun "Bugün oynandı"', (t) async {
      await finish(t, GameIds.groups, summary: 'Dörtlü Bul · 1 hata');
      await finish(t, GameIds.dailyWord, summary: 'Günün Kelimesi · 4/6');
      await pumpGames(t);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('1 hata'), findsOneWidget);
      expect(find.text('Bugün oynandı'), findsOneWidget);
      final card = find.ancestor(of: find.text('Bugün oynandı'), matching: find.byType(GameCard));
      expect(t.widget<GameCard>(card).game.id, GameIds.dailyWord);
      expect(find.text('Oyna'), findsNWidgets(2), reason: 'ilk adım ve bitmiş adımdan sonraki adım açık');
    });

    testWidgets('tur bitince özet kartı: ✓/✗ ve özetler, tek Paylaş; kutlama bir kez', (t) async {
      await finish(t, GameIds.puzzle, summary: 'Bursa Yapbozu · 1:24');
      await finish(t, GameIds.groups, success: false, summary: 'Dörtlü Bul · 4 hata');
      await finish(t, GameIds.older, summary: 'Hangisi Daha Eski? · 7 seri');
      await pumpGames(t);
      expect(find.text('Tur tamam!'), findsOneWidget);
      expect(find.text('3/3'), findsOneWidget);
      expect(find.text('1:24'), findsOneWidget);
      expect(find.text('Bu sefer olmadı · 4 hata'), findsOneWidget);
      expect(find.text('7 seri'), findsOneWidget);
      expect(find.text('Paylaş'), findsOneWidget);
      expect(find.text('Oyna'), findsNothing);
      expect(t.widget<CelebrationOverlay>(find.byType(CelebrationOverlay)).play, isTrue);
      expect(tour.shouldCelebrate, isFalse);
      expect(
        tour.shareText(title: 'Bursa Günün Turu · 16 Aralık', gameName: (id) => catalog.firstWhere((g) => g.id == id).title),
        'Bursa Günün Turu · 16 Aralık\n🟩 Bursa Yapbozu · 1:24\n🟥 Dörtlü Bul\n🟩 Hangisi Daha Eski? · 7 seri\n',
      );

      // Sayfa yeniden açılınca kutlama tekrar etmez.
      await t.pumpWidget(const SizedBox());
      await pumpGames(t);
      expect(t.widget<CelebrationOverlay>(find.byType(CelebrationOverlay)).play, isFalse);
      expect(find.text('Paylaş'), findsOneWidget);
    });

    testWidgets('tur deposu kayıtlı değilse tur kartı yok, tüm oyunlar listede', (t) async {
      await sl.unregister<DailyTourController>();
      await pumpGames(t);
      expect(find.byType(DailyTourCard), findsNothing);
      expect(find.text('Diğer oyunlar'), findsNothing);
      expect(find.text('Tüm oyunlar'), findsOneWidget);
      expect(otherGames(t), [for (final g in catalog) g.id]);
    });

    // 320 px, sayfa kenar boşluğu 20: tur kartı ve oyun kartları en büyük yazıda, iki dilde, açık/koyu temada sığar.
    for (final locale in ['tr', 'en']) {
      for (final dark in [false, true]) {
        testWidgets('320 px, $locale, yazı 2.0, ${dark ? 'koyu' : 'açık'}: taşma yok (boş, yarım ve biten tur)', (t) async {
          when(() => repo.tournament()).thenAnswer(
            (_) async => Success(Tournament(id: 't', title: 'Bursa Bilgi Turnuvası', gameId: GameIds.quiz, totalPrize: 5000, endsAt: DateTime(2026, 12, 20), rank: 37, participants: 1284)),
          );
          final theme = dark ? AppTheme.dark : AppTheme.light;
          await pumpGames(t, locale: locale, theme: theme, scale: 2, size: const Size(320, 4000));
          expect(t.takeException(), isNull);
          expect(t.getRect(find.byType(DailyTourCard)).width, 280);

          await finish(t, GameIds.puzzle, success: false, summary: 'Bursa Yapbozu · 1:24');
          await finish(t, GameIds.dailyWord, summary: 'Günün Kelimesi · 4/6');
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          await finish(t, GameIds.groups, summary: 'Dörtlü Bul · 0 hata');
          await finish(t, GameIds.older, summary: 'Hangisi Daha Eski? · 12 seri');
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(find.text(locale == 'tr' ? 'Paylaş' : 'Share'), findsOneWidget);
          expect(find.byType(GameCard), findsNWidgets(3));
          expect(find.byType(TournamentCard), findsOneWidget);
          for (final r in [
            t.getRect(find.byType(DailyTourCard)),
            for (final e in find.byType(GameCard).evaluate()) t.getRect(find.byWidget(e.widget)),
          ]) {
            expect(r.right, lessThanOrEqualTo(300));
          }
        });
      }
    }

    // Tur puanı (karar 17 Ara): kart panel kuralını, haftayı ve bugünün sonucunu depodan okur; depo değişince güncellenir.
    group('puan satırı ve hafta şeridi', () {
      const rules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));

      setUp(() => when(() => repo.tourRules()).thenAnswer((_) async => const Success(rules)));

      /// Bu haftanın geçmiş [days] gününü (pazartesiden) hatasız bitmiş say: o günün saatiyle ayrı bir tur deposu yazar.
      Future<void> perfectDays(WidgetTester t, int days) => t.runAsync(() async {
        for (var i = 0; i < days; i++) {
          final day = DateTime(2026, 12, 14 + i, 10);
          final past = DailyTourController(await CacheStore.create(), clock: () => day);
          for (final s in past.today!.steps) {
            await past.markFinished(s.gameId, GameFinish(sessionId: s.gameId, durationMs: 1, success: true));
          }
        }
      });

      testWidgets('kural gelince: "Üçünü de doğru bitir +15 BUAN"; pazartesi ve salı hatasızsa "7/7 olursa +95 BUAN bonus"', (t) async {
        await perfectDays(t, 2);
        await pumpGames(t);
        expect(tour.rules, rules);
        expect(find.text('Üçünü de doğru bitir'), findsOneWidget);
        expect(find.text('+15 BUAN'), findsOneWidget);
        expect(find.text('Bu hafta 2/7 hatasız gün'), findsOneWidget);
        expect(find.text('7/7 olursa +95 BUAN bonus'), findsOneWidget);
      });

      testWidgets('bir oyun kaybedilince bugün tur puanı yok, tur sürer; geçmiş gün oynanmadıysa hafta bonusu kaçtı', (t) async {
        await pumpGames(t);
        expect(find.text('Bu haftanın bonusu kaçtı, pazartesi yeniden'), findsOneWidget, reason: 'pazartesi ve salı oynanmadı');

        await finish(t, GameIds.puzzle, success: false);
        await t.pumpAndSettle();
        expect(find.text('Bir oyun kaçtı: bugün tur puanı yok'), findsOneWidget);
        expect(find.text('Turu yine bitirebilirsin, yarın yeni şans var.'), findsOneWidget);
        expect(find.text('Oyna'), findsOneWidget, reason: 'sıradaki adım açık');
        expect(find.text('Bu hafta 0/7 hatasız gün'), findsOneWidget);
      });

      testWidgets('üçü de doğru: işleniyor → sonuç kaydedilince "+15 BUAN kazandın"', (t) async {
        await pumpGames(t);
        await finish(t, GameIds.puzzle);
        await finish(t, GameIds.groups);
        await finish(t, GameIds.older);
        await t.pumpAndSettle();
        expect(find.text('Tur puanın işleniyor…'), findsOneWidget);
        expect(find.text('Bu hafta 1/7 hatasız gün'), findsOneWidget);

        await t.runAsync(() => tour.saveClaim(TourRewardKind.daily, const GameScoreResult(awarded: 15)));
        await t.pumpAndSettle();
        expect(find.text('+15 BUAN kazandın'), findsOneWidget);
        expect(find.text('Tur puanın işleniyor…'), findsNothing);
      });

      testWidgets('misafir: "Tur puanı için giriş yap"', (t) async {
        await finish(t, GameIds.puzzle);
        await finish(t, GameIds.groups);
        await finish(t, GameIds.older);
        await t.runAsync(() => tour.saveClaim(TourRewardKind.daily, const GameScoreResult(signInRequired: true)));
        await pumpGames(t);
        expect(find.text('Tur puanı için giriş yap'), findsOneWidget);
      });
    });
  });

  group('Oyun merkezi: süzgeç, rekor, Yeni', () {
    late DailyTourController tour;
    late GameRecords records;
    // 16 Aralık 2026'nın turu (8 günlük oyunlu katalog): Mini Sudoku, Günün Kelimesi, Nerede Bu?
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
      tour = DailyTourController(store, clock: () => now);
      records = GameRecords(store);
      sl
        ..registerSingleton<CacheStore>(store)
        ..registerSingleton<DailyTourController>(tour)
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
          for (final id in [...DailyTourController.pool, GameIds.speedTap, GameIds.mathSprint])
            GoRoute(path: GameRoutes.of(id)!, builder: (c, s) => _FakeGame(id: id, tour: tour)),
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

    testWidgets('kategori süzgeci: Tümü · Kelime · Zekâ · Hız · Bursa; turdakiler hiçbir kategoride ızgarada yok', (t) async {
      await pumpHub(t);
      final all = [
        GameIds.puzzle,
        GameIds.groups,
        GameIds.older,
        GameIds.wordSearch,
        GameIds.target,
        GameIds.speedTap,
        GameIds.mathSprint,
        GameIds.memory,
        GameIds.merge2048,
        GameIds.chess,
      ];
      expect(grid(t), all);
      expect(t.widget<FilterPill>(find.widgetWithText(FilterPill, 'Tümü')).selected, isTrue);

      await select(t, 'Kelime');
      expect(grid(t), [GameIds.groups, GameIds.wordSearch]);
      expect(t.widget<FilterPill>(find.widgetWithText(FilterPill, 'Kelime')).selected, isTrue);
      await select(t, 'Zekâ');
      expect(grid(t), [GameIds.target, GameIds.merge2048, GameIds.chess], reason: 'Mini Sudoku bugün turda');
      await select(t, 'Hız');
      expect(grid(t), [GameIds.speedTap, GameIds.mathSprint]);
      await select(t, 'Bursa');
      expect(grid(t), [GameIds.puzzle, GameIds.older, GameIds.memory]);
      await select(t, 'Tümü');
      expect(grid(t), all);
    });

    testWidgets('seçili kategorinin bütün oyunları turdaysa kısa boş durum', (t) async {
      // 7 oyunlu katalogda tur: Dörtlü Bul, Hangisi Daha Eski?, Mini Sudoku → Zekâ'nın tek oyunu turda.
      when(() => repo.games()).thenAnswer(
        (_) async => Success([...full.take(5), full[10], full[7]]),
      );
      await pumpHub(t);
      expect(tour.today!.steps.map((s) => s.gameId), [GameIds.groups, GameIds.older, GameIds.sudoku]);
      await select(t, 'Zekâ');
      expect(find.byType(GameCard), findsNothing);
      expect(find.text('Bu kategorinin oyunları bugün Günün Turu’nda. Yukarıdan oyna!'), findsOneWidget);
      expect(find.text('Diğer oyunlar'), findsOneWidget, reason: 'başlık ve süzgeç kalır');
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
      expect(find.text('Tur 0/3'), findsOneWidget);

      await t.runAsync(() => records.submit(GameIds.speedTap, 15004, lowerIsBetter: true));
      await t.pump();
      expect(find.text('En iyi 15,00 sn'), findsOneWidget);
    });

    testWidgets('"Yeni" rozeti hiç oynanmamış yeni oyunlarda; açılınca kalkar', (t) async {
      await t.runAsync(() => records.submit(GameIds.speedTap, 18420, lowerIsBetter: true));
      await pumpHub(t);
      String? newOn(Element e) => (e.widget as GameCard).isNew ? (e.widget as GameCard).game.id : null;
      List<String> fresh() => [for (final e in find.byType(GameCard).evaluate()) ?newOn(e)];
      // Mini Sudoku turda, Hızlı Parmak oynandı.
      expect(fresh(), [GameIds.wordSearch, GameIds.target, GameIds.mathSprint, GameIds.merge2048, GameIds.chess]);
      expect(find.text('YENİ'), findsNWidgets(5));

      await t.tap(find.text('Hedef Sayı'));
      await t.pumpAndSettle();
      expect(find.text('oyun:${GameIds.target}'), findsOneWidget);
      await t.tap(find.text('geri'));
      await t.pumpAndSettle();
      expect(fresh(), [GameIds.wordSearch, GameIds.mathSprint, GameIds.merge2048, GameIds.chess], reason: 'açılan oyun bitmese de yeni değil');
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

/// Sahte oyun ekranı: bitince turu işaretler ve Oyunlar sayfasına döner; sonuç panelindeki gibi "Sıradaki" düğmesi.
class _FakeGame extends StatelessWidget {
  const _FakeGame({required this.id, required this.tour});

  final String id;
  final DailyTourController tour;

  Future<void> _finish(BuildContext c, {required bool success}) async {
    await tour.markFinished(id, GameFinish(sessionId: id, durationMs: 1, success: success, summary: 'Oyun · 1:24'));
    if (c.mounted) c.pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      children: [
        Text('oyun:$id'),
        TextButton(onPressed: () => _finish(context, success: true), child: const Text('kazan')),
        TextButton(onPressed: () => _finish(context, success: false), child: const Text('kaybet')),
        TextButton(onPressed: () => context.pop(), child: const Text('geri')),
        TourNextButton(gameId: id),
      ],
    ),
  );
}

