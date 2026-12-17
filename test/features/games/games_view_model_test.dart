import 'dart:async';
import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/view_model/games_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/view_model/memory_game_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_reward_note.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_category.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

void main() {
  late _Repo repo;
  const games = [Game(id: 'g1', title: 'Bilgi', kind: GameKind.quiz), Game(id: 'g2', title: 'Hafıza', kind: GameKind.memory)];
  final tournament = Tournament(id: 't', title: 'Turnuva', gameId: 'g1', totalPrize: 5000, endsAt: DateTime(2026, 10, 19));

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));
  setUp(() => repo = _Repo());

  group('GamesViewModel', () {
    test('oyunlar + turnuva', () async {
      when(() => repo.games()).thenAnswer((_) async => const Success(games));
      when(() => repo.tournament()).thenAnswer((_) async => Success(tournament));
      final vm = GamesViewModel(repo);
      await vm.load();
      expect(vm.state.dataOrNull!.games, games);
      expect(vm.state.dataOrNull!.tournament, tournament);
      expect(vm.gameById('g1')!.kind, GameKind.quiz);
      expect(vm.gameById('x'), isNull);
      verifyNever(() => repo.tourRules());
      verifyNever(() => repo.claimTourIfDue());
    });

    test('turnuva hatası listeyi engellemez', () async {
      when(() => repo.games()).thenAnswer((_) async => const Success(games));
      when(() => repo.tournament()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = GamesViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<GamesHub>>());
      expect(vm.state.dataOrNull!.tournament, isNull);
    });

    test('oyun listesi hatası → hata durumu; boş → boş durum', () async {
      when(() => repo.games()).thenAnswer((_) async => const Failure(NetworkException()));
      when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
      final vm = GamesViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewError<GamesHub>>());
      when(() => repo.games()).thenAnswer((_) async => const Success([]));
      await vm.load();
      expect(vm.state, isA<ViewEmpty<GamesHub>>());
    });

    test('oyundan dönünce sessiz yenileme: iskelet yok, yeni hak gelir; hata eldeki listeyi bozmaz', () async {
      const word = Game(id: GameIds.dailyWord, title: 'Kelime', kind: GameKind.dailyWord, reward: 100, playsPerDay: 1, playsLeft: 1);
      when(() => repo.games()).thenAnswer((_) async => const Success([word]));
      when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
      final vm = GamesViewModel(repo);
      await vm.load();
      final states = <ViewState<GamesHub>>[];
      vm.addListener(() => states.add(vm.state));

      when(() => repo.games()).thenAnswer((_) async => Success([word.copyWith(playsLeft: 0)]));
      await vm.refreshQuietly();
      expect(states.whereType<ViewLoading<GamesHub>>(), isEmpty, reason: 'iskelet yanıp sönmez');
      expect(vm.gameById(GameIds.dailyWord)!.playsLeft, 0);

      when(() => repo.games()).thenAnswer((_) async => const Failure(NetworkException()));
      await vm.refreshQuietly();
      expect(vm.state, isA<ViewSuccess<GamesHub>>());
      expect(vm.gameById(GameIds.dailyWord)!.playsLeft, 0);
    });

    test('kategori seçimi: başta Tümü, seçilince bildirir, aynı seçim bildirmez; yenilemede kalır', () async {
      when(() => repo.games()).thenAnswer((_) async => const Success(games));
      when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
      final vm = GamesViewModel(repo);
      await vm.load();
      expect(vm.category, isNull);
      var notified = 0;
      vm.addListener(() => notified++);
      vm.selectCategory(GameCategory.speed);
      vm.selectCategory(GameCategory.speed);
      expect((vm.category, notified), (GameCategory.speed, 1));
      await vm.refreshQuietly();
      expect(vm.category, GameCategory.speed);
      vm.selectCategory(null);
      expect(vm.category, isNull);
    });

    test('sessiz yenileme: liste hiç yüklenmediyse normal yükleme', () async {
      when(() => repo.games()).thenAnswer((_) async => const Success(games));
      when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
      final vm = GamesViewModel(repo);
      await vm.refreshQuietly();
      expect(vm.state.dataOrNull!.games, games);
    });
  });

  group('GamesViewModel · Günün Turu', () {
    late DailyTourController tour;
    const catalog = [
      Game(id: GameIds.dailyWord, title: 'Kelime', kind: GameKind.dailyWord),
      Game(id: GameIds.older, title: 'Eski', kind: GameKind.older),
      Game(id: GameIds.memory, title: 'Hafıza', kind: GameKind.memory),
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tour = DailyTourController(await CacheStore.create(), clock: () => DateTime(2026, 12, 16, 10));
      when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
      when(() => repo.tourRules()).thenAnswer((_) async => const Success(TourRewardRules.none));
      when(() => repo.claimTourIfDue()).thenAnswer((_) async {});
    });

    test('gelen katalog tura verilir: tur katalogdaki günlük oyunlardan, katalog sırasıyla', () async {
      when(() => repo.games()).thenAnswer((_) async => const Success(catalog));
      var notified = 0;
      tour.addListener(() => notified++);
      final vm = GamesViewModel(repo, tour: tour);
      await vm.load();
      expect(notified, greaterThan(0));
      expect(tour.today!.steps.map((s) => s.gameId), [GameIds.dailyWord, GameIds.older]);
      expect(tour.gameOf(GameIds.older)!.title, 'Eski');
      expect(tour.gameOf(GameIds.memory)!.title, 'Hafıza', reason: 'katalogdaki her oyun bulunur');
    });

    test('liste hata verip önbellekten gelince de tur önbellekteki katalogla kurulur', () async {
      when(() => repo.games()).thenAnswer((_) async => const Failure(NetworkException(), cached: catalog));
      final vm = GamesViewModel(repo, tour: tour);
      await vm.load();
      expect(vm.state, isA<ViewError<GamesHub>>());
      expect(tour.gameOf(GameIds.dailyWord), isNotNull);
      expect(tour.today!.steps, hasLength(2));
    });

    test('tur kuralları oyunlarla aynı anda istenir ve tura verilir; katalogla tur kurulunca tur puanı beklenmeden tetiklenir', () async {
      const rules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));
      final list = Completer<ApiResult<List<Game>>>();
      final claim = Completer<void>();
      bool? catalogReady;
      when(() => repo.games()).thenAnswer((_) => list.future);
      when(() => repo.tourRules()).thenAnswer((_) async => const Success(rules));
      when(() => repo.claimTourIfDue()).thenAnswer((_) {
        catalogReady = tour.gameOf(GameIds.dailyWord) != null;
        return claim.future;
      });
      final vm = GamesViewModel(repo, tour: tour);
      final loading = vm.load();
      await pumpEventQueue();
      verify(() => repo.tourRules()).called(1);
      verifyNever(() => repo.claimTourIfDue());

      list.complete(const Success(catalog));
      await loading; // tur puanı isteği (claim) hâlâ yolda: liste beklemez
      expect(vm.state, isA<ViewSuccess<GamesHub>>());
      expect(tour.rules, rules);
      expect(catalogReady, isTrue);
      verify(() => repo.claimTourIfDue()).called(1);

      when(() => repo.games()).thenAnswer((_) async => const Success(catalog));
      await vm.refreshQuietly();
      verify(() => repo.tourRules()).called(1);
      // Oyundan dönünce kalan puan yeniden denenir.
      verify(() => repo.claimTourIfDue()).called(1);
      claim.complete();
    });

    test('kurallar alınamazsa eldeki kurallar kalır; kural ve tur puanı hatası listeyi bozmaz', () async {
      const rules = TourRewardRules(daily: TourRewardRule(amount: 15));
      tour.rules = rules;
      when(() => repo.games()).thenAnswer((_) async => const Success(catalog));
      when(() => repo.tourRules()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = GamesViewModel(repo, tour: tour);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<GamesHub>>());
      expect(tour.rules, rules);

      when(() => repo.tourRules()).thenThrow(StateError('beklenmedik'));
      when(() => repo.claimTourIfDue()).thenThrow(StateError('beklenmedik'));
      await vm.refreshQuietly();
      expect(vm.state, isA<ViewSuccess<GamesHub>>());
      expect(tour.rules, rules);

      when(() => repo.tourRules()).thenAnswer((_) async => const Success(TourRewardRules.none));
      await vm.refreshQuietly();
      expect(tour.rules, TourRewardRules.none, reason: 'panelde kural kalktı');
    });

    group('panelin oyun ayarları', () {
      late GameSettingsController settings;
      final closedOlder = GameSettings.of(const [GameSetting(gameId: GameIds.older, enabled: false, threshold: 9)]);

      setUp(() {
        settings = GameSettingsController();
        when(() => repo.games()).thenAnswer((_) async => const Success(catalog));
      });

      test('ayarlar oyunlarla aynı anda istenir, controller\'a yazılır; kapalı oyun listede ve turda yok', () async {
        final list = Completer<ApiResult<List<Game>>>();
        when(() => repo.games()).thenAnswer((_) => list.future);
        when(() => repo.gameSettings()).thenAnswer((_) async => Success(closedOlder));
        final vm = GamesViewModel(repo, tour: tour, settings: settings);
        final loading = vm.load();
        await pumpEventQueue();
        verify(() => repo.gameSettings()).called(1);
        list.complete(const Success(catalog));
        await loading;

        expect(settings.settings, closedOlder);
        expect(settings.thresholdOf(GameIds.older), 9);
        expect(vm.state.dataOrNull!.games.map((g) => g.id), [GameIds.dailyWord, GameIds.memory]);
        expect(vm.gameById(GameIds.older), isNull);
        expect(tour.today!.steps.map((s) => s.gameId), [GameIds.dailyWord], reason: 'tur kapalı oyunu seçmez');
        expect(tour.gameOf(GameIds.older), isNull);
      });

      test('oyun yeniden açılınca listeye ve tura döner', () async {
        when(() => repo.gameSettings()).thenAnswer((_) async => Success(closedOlder));
        final vm = GamesViewModel(repo, tour: tour, settings: settings);
        await vm.load();
        expect(vm.gameById(GameIds.older), isNull);

        when(() => repo.gameSettings()).thenAnswer((_) async => const Success(GameSettings.none));
        await vm.refreshQuietly();
        expect(settings.settings, GameSettings.none);
        expect(vm.gameById(GameIds.older), isNotNull);
        expect(tour.today!.steps.map((s) => s.gameId), [GameIds.dailyWord, GameIds.older]);
      });

      test('ayar gelmezse (hata ya da istisna) eldeki ayar kalır; hata önbellekteki son ayarı taşıyorsa o', () async {
        settings.settings = closedOlder;
        when(() => repo.gameSettings()).thenAnswer((_) async => const Failure(ServerException()));
        final vm = GamesViewModel(repo, tour: tour, settings: settings);
        await vm.load();
        expect(vm.state, isA<ViewSuccess<GamesHub>>());
        expect(settings.settings, closedOlder);
        expect(vm.gameById(GameIds.older), isNull, reason: 'eldeki ayarla süzülür');

        when(() => repo.gameSettings()).thenThrow(StateError('beklenmedik'));
        await vm.refreshQuietly();
        expect(settings.settings, closedOlder);
        expect(vm.gameById(GameIds.older), isNull);

        final closedWord = GameSettings.of(const [GameSetting(gameId: GameIds.dailyWord, enabled: false)]);
        when(() => repo.gameSettings()).thenAnswer((_) async => Failure(const ServerException(), cached: closedWord));
        await vm.refreshQuietly();
        expect(settings.settings, closedWord);
        expect(vm.state.dataOrNull!.games.map((g) => g.id), [GameIds.older, GameIds.memory]);
      });

      test('liste önbellekten gelince de kapalı oyun süzülür; controller yoksa gelen ayarla süzülür', () async {
        when(() => repo.games()).thenAnswer((_) async => const Failure(NetworkException(), cached: catalog));
        when(() => repo.gameSettings()).thenAnswer((_) async => Success(closedOlder));
        final vm = GamesViewModel(repo, tour: tour);
        await vm.load();
        expect(vm.state, isA<ViewError<GamesHub>>());
        expect(vm.state.dataOrPrevious!.games.map((g) => g.id), [GameIds.dailyWord, GameIds.memory]);
        expect(tour.today!.steps.map((s) => s.gameId), [GameIds.dailyWord]);
      });

      test('kapalı oyunun turnuvası gizlenir', () async {
        when(() => repo.tournament()).thenAnswer((_) async => Success(tournament.copyWith(gameId: GameIds.older)));
        when(() => repo.gameSettings()).thenAnswer((_) async => Success(closedOlder));
        final vm = GamesViewModel(repo, settings: settings);
        await vm.load();
        expect(vm.state.dataOrNull!.tournament, isNull);

        when(() => repo.gameSettings()).thenAnswer((_) async => const Success(GameSettings.none));
        await vm.refreshQuietly();
        expect(vm.state.dataOrNull!.tournament!.gameId, GameIds.older);
      });
    });

    test('liste hiç gelmezse tur kataloğu beklemeden havuzun tamamıyla kalır', () async {
      when(() => repo.games()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = GamesViewModel(repo, tour: tour);
      await vm.load();
      expect(tour.gameOf(GameIds.dailyWord), isNull);
      expect(tour.today!.steps, hasLength(3));
    });
  });

  test('kazanılabilir puan: hak bittiyse 0, sınırsızda tutar', () {
    const g = Game(id: 'g', title: 'G', reward: 100, playsPerDay: 1, playsLeft: 1);
    expect(g.earnableReward, 100);
    expect(g.copyWith(playsLeft: 0).earnableReward, 0);
    expect(g.copyWith(playsPerDay: null, playsLeft: 0).earnableReward, 100);
    expect(g.copyWith(reward: 0).earnableReward, 0);
  });

  group('MemoryGameViewModel', () {
    MemoryGameViewModel make() => MemoryGameViewModel(repo, gameId: 'g2', pairs: 2, random: math.Random(1), mismatchDelay: Duration.zero);

    (int, int) pairOf(MemoryGameViewModel vm, int symbol) {
      final idx = [
        for (var i = 0; i < vm.deck.length; i++)
          if (vm.deck[i] == symbol) i,
      ];
      return (idx[0], idx[1]);
    }

    test('eşleşmeyenler kapanır, hepsi eşleşince skor gönderilir', () async {
      when(
        () => repo.finish(any(), any()),
      ).thenAnswer((_) async => const Success(GameScoreResult(awarded: 80)));
      final vm = make();
      expect(vm.deck, hasLength(4));
      final (a0, a1) = pairOf(vm, 0);
      final (b0, b1) = pairOf(vm, 1);

      await vm.flip(a0);
      await vm.flip(b0);
      expect(vm.isFaceUp(a0), isFalse, reason: 'eşleşmedi → kapandı');
      expect(vm.moves, 1);

      await vm.flip(a0);
      await vm.flip(a1);
      expect(vm.isMatched(a0) && vm.isMatched(a1), isTrue);
      await vm.flip(a0);
      expect(vm.moves, 2, reason: 'eşleşmiş karta dokunmak hamle sayılmaz');

      await vm.flip(b0);
      await vm.flip(b1);
      expect(vm.finished, isTrue);
      expect(vm.result!.awarded, 80);
      final sent = verify(() => repo.finish('g2', captureAny())).captured.single as GameFinish;
      expect(sent.moves, 3);

      vm.restart();
      expect(vm.finished, isFalse);
      expect(vm.moves, 0);
      expect(vm.result, isNull);
    });

    test('skor gönderimi başarısızsa yeniden denenir', () async {
      when(
        () => repo.finish(any(), any()),
      ).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = make();
      for (final s in [0, 1]) {
        final (x, y) = pairOf(vm, s);
        await vm.flip(x);
        await vm.flip(y);
      }
      expect(vm.submitFailed, isTrue);
      when(
        () => repo.finish(any(), any()),
      ).thenAnswer((_) async => const Success(GameScoreResult(awarded: 80)));
      await vm.retrySubmit();
      expect(vm.submitFailed, isFalse);
      expect(vm.result!.awarded, 80);
    });
  });
}
