import 'dart:async';
import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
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

  group('GamesViewModel · günün kaydı ve panel ayarları', () {
    late GameDayController day;
    const catalog = [
      Game(id: GameIds.dailyWord, title: 'Kelime', kind: GameKind.dailyWord, reward: 5, playsPerDay: 1, playsLeft: 1),
      Game(id: GameIds.older, title: 'Eski', kind: GameKind.older, reward: 5, playsPerDay: 1, playsLeft: 1),
      Game(id: GameIds.memory, title: 'Hafıza', kind: GameKind.memory, reward: 5, playsPerDay: 1, playsLeft: 1),
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      day = GameDayController(await CacheStore.create(), clock: () => DateTime(2026, 12, 30, 10));
      when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
    });

    test('gelen katalog günün kaydına verilir: sıradaki oyun katalog sırasıyla', () async {
      when(() => repo.games()).thenAnswer((_) async => const Success(catalog));
      var notified = 0;
      day.addListener(() => notified++);
      final vm = GamesViewModel(repo, day: day);
      expect(day.hasRewards, isFalse);
      await vm.load();
      expect(notified, greaterThan(0));
      expect(day.hasRewards, isTrue);
      expect(day.nextEarnable(GameIds.dailyWord)!.id, GameIds.older);
    });

    test('liste hata verip önbellekten gelince de önbellekteki katalog verilir; hiç gelmezse kayıt puansız kalır', () async {
      when(() => repo.games()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = GamesViewModel(repo, day: day);
      await vm.load();
      expect(day.hasRewards, isFalse);
      when(() => repo.games()).thenAnswer((_) async => const Failure(NetworkException(), cached: catalog));
      await vm.load();
      expect(vm.state, isA<ViewError<GamesHub>>());
      expect(day.nextEarnable(GameIds.older)!.id, GameIds.memory);
    });

    group('panelin oyun ayarları', () {
      late GameSettingsController settings;
      final closedOlder = GameSettings.of(const [GameSetting(gameId: GameIds.older, enabled: false, threshold: 9)]);

      setUp(() {
        settings = GameSettingsController();
        when(() => repo.games()).thenAnswer((_) async => const Success(catalog));
      });

      test('ayarlar oyunlarla aynı anda istenir, controller\'a yazılır; kapalı oyun listede ve sırada yok', () async {
        final list = Completer<ApiResult<List<Game>>>();
        when(() => repo.games()).thenAnswer((_) => list.future);
        when(() => repo.gameSettings()).thenAnswer((_) async => Success(closedOlder));
        final vm = GamesViewModel(repo, day: day, settings: settings);
        final loading = vm.load();
        await pumpEventQueue();
        verify(() => repo.gameSettings()).called(1);
        list.complete(const Success(catalog));
        await loading;

        expect(settings.settings, closedOlder);
        expect(settings.thresholdOf(GameIds.older), 9);
        expect(vm.state.dataOrNull!.games.map((g) => g.id), [GameIds.dailyWord, GameIds.memory]);
        expect(vm.gameById(GameIds.older), isNull);
        expect(day.nextEarnable(GameIds.dailyWord)!.id, GameIds.memory, reason: 'kapalı oyun önerilmez');
      });

      test('oyun yeniden açılınca listeye ve sıraya döner', () async {
        when(() => repo.gameSettings()).thenAnswer((_) async => Success(closedOlder));
        final vm = GamesViewModel(repo, day: day, settings: settings);
        await vm.load();
        expect(vm.gameById(GameIds.older), isNull);

        when(() => repo.gameSettings()).thenAnswer((_) async => const Success(GameSettings.none));
        await vm.refreshQuietly();
        expect(settings.settings, GameSettings.none);
        expect(vm.gameById(GameIds.older), isNotNull);
        expect(day.nextEarnable(GameIds.dailyWord)!.id, GameIds.older);
      });

      test('ayar gelmezse (hata ya da istisna) eldeki ayar kalır; hata önbellekteki son ayarı taşıyorsa o', () async {
        settings.settings = closedOlder;
        when(() => repo.gameSettings()).thenAnswer((_) async => const Failure(ServerException()));
        final vm = GamesViewModel(repo, day: day, settings: settings);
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
        final vm = GamesViewModel(repo, day: day);
        await vm.load();
        expect(vm.state, isA<ViewError<GamesHub>>());
        expect(vm.state.dataOrPrevious!.games.map((g) => g.id), [GameIds.dailyWord, GameIds.memory]);
        expect(day.nextEarnable(GameIds.dailyWord)!.id, GameIds.memory);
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
