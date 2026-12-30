import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/view/chess_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/view_model/chess_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/view/math_sprint_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/view_model/math_sprint_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/data/merge_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/view/merge_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/view_model/merge_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/widgets/merge_board_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/speed_tap/view/speed_tap_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/speed_tap/view_model/speed_tap_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/view_model/memory_game_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/memory_game_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'frame/frame_test_app.dart';

class _Repo extends Mock implements GamesRepository {}

/// Sınırsız oyunların puanı: hedefe ulaşan oyun gönderilir, ulaşmayan gönderilmez; ekranda hedef satırı yalnız bugün puan
/// alınabiliyorsa durur.
void main() {
  late _Repo repo;
  late CacheStore store;
  late GameRecords records;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      for (final id in [GameIds.speedTap, GameIds.mathSprint, GameIds.memory, GameIds.merge2048, GameIds.chess]) GameIntro.storeKey(id): true,
    });
    store = await CacheStore.create();
    records = GameRecords(store);
    repo = _Repo();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    await sl.reset();
    sl.registerSingleton<CacheStore>(store);
  });
  tearDown(() => sl.reset());

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));
  List<GameFinish> sent(String id) => verify(() => repo.finish(id, captureAny())).captured.cast<GameFinish>();

  group('Hızlı Parmak', () {
    var now = Duration.zero;
    Future<SpeedTapViewModel> run(Duration total, {int? threshold}) async {
      final vm = SpeedTapViewModel(
        records: records,
        repository: repo,
        threshold: threshold,
        clock: () => now,
        random: () => math.Random(1),
        countdownStep: Duration.zero,
        penaltyFlash: Duration.zero,
      )..start();
      await pumpEventQueue();
      for (var n = 1; n <= SpeedTapViewModel.count; n++) {
        if (n == SpeedTapViewModel.count) now += total;
        vm.tap(n);
      }
      await pumpEventQueue();
      return vm;
    }

    test('45 saniyede biten koşu gönderilir ve puan gelir; 45,01 saniye gönderilmez', () async {
      final hit = await run(const Duration(seconds: 45));
      expect((hit.threshold, hit.goalMet, hit.result?.awarded), (45, true, 5));
      expect(sent(GameIds.speedTap).single.success, isTrue);
      hit.dispose();
      final miss = await run(const Duration(milliseconds: 45010));
      expect((miss.goalMet, miss.result), (false, null));
      verifyNoMoreInteractions(repo);
      miss.dispose();
    });

    test('hedef panelden: 30 saniye', () async {
      final vm = await run(const Duration(seconds: 31), threshold: 30);
      expect(vm.goalMet, isFalse);
      verifyZeroInteractions(repo);
      vm.dispose();
    });
  });

  test('Hızlı Hesap: 12 doğru gönderilir, 11 doğru gönderilmez', () async {
    Future<MathSprintViewModel> run(int correct) async {
      final vm = MathSprintViewModel(records: records, repository: repo, random: math.Random(1))..start();
      for (var i = 0; i < 3; i++) {
        vm.advance(const Duration(seconds: 1));
      }
      for (var i = 0; i < correct; i++) {
        vm.answer(vm.question!.answer);
      }
      vm.advance(const Duration(seconds: 61));
      await settle();
      expect(vm.phase, SprintPhase.finished);
      return vm;
    }

    final miss = await run(11);
    expect((miss.threshold, miss.goalMet), (12, false));
    verifyZeroInteractions(repo);
    miss.dispose();
    final hit = await run(12);
    expect(hit.result?.awarded, 5);
    expect(sent(GameIds.mathSprint).single.score, 12);
    hit.dispose();
  });

  test('Hafıza: hedefi aşan oyun "başarısız" gider (deponun puan istemediği), hedefteki başarılı', () async {
    Future<MemoryGameViewModel> run({required bool miss}) async {
      final vm = MemoryGameViewModel(repo, gameId: GameIds.memory, threshold: 6, random: math.Random(1), mismatchDelay: Duration.zero);
      final at = {for (var s = 0; s < 6; s++) s: [for (var i = 0; i < vm.deck.length; i++) if (vm.deck[i] == s) i]};
      if (miss) {
        await vm.flip(at[0]![0]);
        await vm.flip(at[1]![0]);
      }
      for (var s = 0; s < 6; s++) {
        await vm.flip(at[s]![0]);
        await vm.flip(at[s]![1]);
      }
      await settle();
      return vm;
    }

    final hit = await run(miss: false);
    expect((hit.moves, hit.goalMet), (6, true));
    final over = await run(miss: true);
    expect((over.moves, over.goalMet), (7, false));
    expect([for (final f in sent(GameIds.memory)) f.success], [true, false]);
    hit.dispose();
    over.dispose();
  });

  group('2048', () {
    final day = DateTime(2026, 12, 30, 10);
    MergeViewModel open({DateTime? at, int? threshold}) =>
        MergeViewModel(store: store, records: records, repository: repo, threshold: threshold, random: math.Random(3), resultDelay: Duration.zero, clock: () => at ?? day);
    Future<void> saved(List<int> cells) => store.writeJson(MergeViewModel.storeKey, {'cells': cells, 'score': 0});
    final near = [128, 128, ...List.filled(14, 0)];

    test('256 yapıldığı anda bir kez gönderilir, oyun sürer', () async {
      await saved(near);
      final vm = open()..move(MergeDirection.left);
      await settle();
      expect((vm.phase, vm.goalPassed, vm.result?.awarded), (MergePhase.playing, true, 5));
      for (final d in MergeDirection.values) {
        vm.move(d);
      }
      await settle();
      expect(sent(GameIds.merge2048), hasLength(1));
      vm.dispose();
    });

    test('dünden kalan tahtada karo zaten varsa istenmez; yeni oyunda yeniden istenebilir', () async {
      await saved([256, 2, 2, ...List.filled(13, 0)]);
      final vm = open()..move(MergeDirection.left);
      await settle();
      expect(vm.goalPassed, isTrue);
      verifyZeroInteractions(repo);
      vm.restart();
      expect((vm.goalPassed, vm.result), (false, null));
      vm.dispose();
    });

    test('gönderilemeyen puan oyunla saklanır: aynı gün aynı kimlikle yeniden gider, ertesi gün gitmez', () async {
      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
      await saved(near);
      final vm = open()..move(MergeDirection.left);
      await settle();
      expect(vm.submitFailed, isTrue);
      vm.dispose();
      await settle();
      final first = sent(GameIds.merge2048).single.sessionId;

      final next = open(at: day.add(const Duration(days: 1)));
      await settle();
      verifyNoMoreInteractions(repo);
      next.dispose();

      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
      final again = open(at: day.add(const Duration(hours: 2)));
      await settle();
      expect(sent(GameIds.merge2048).single.sessionId, first);
      expect(again.result?.awarded, 5);
      again.dispose();
    });
  });

  group('Satranç', () {
    ChessViewModel open(List<String> replies) {
      var i = 0;
      return ChessViewModel(
        store: store,
        records: records,
        repository: repo,
        engine: (_) async => replies[i++],
        random: math.Random(1),
        thinkTime: Duration.zero,
        resultDelay: const Duration(milliseconds: 1),
      );
    }

    Future<void> play(ChessViewModel vm, List<String> moves) async {
      for (final m in moves) {
        vm
          ..tap(ChessBoard.squareOf(m.substring(0, 2))!)
          ..tap(ChessBoard.squareOf(m.substring(2, 4))!);
        await settle();
      }
    }

    test('telefonu yenen (Kolay) puan alır; yenilen ve iki kişilik oyun almaz', () async {
      final lost = open(['e7e5', 'd8h4'])..start();
      await play(lost, ['f2f3', 'g2g4']);
      expect((lost.phase, lost.humanWon), (ChessPhase.finished, false));
      lost
        ..newGame()
        ..dispose();
      final two = open(const [])
        ..selectMode(ChessMode.twoPlayers)
        ..start();
      await play(two, ['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      expect(two.phase, ChessPhase.finished);
      two
        ..newGame()
        ..dispose();
      verifyZeroInteractions(repo);

      final won = open(['e7e5', 'b8c6', 'g8f6'])
        ..selectMode(ChessMode.phone)
        ..start();
      await play(won, ['e2e4', 'd1h5', 'f1c4', 'h5f7']);
      expect((won.humanWon, won.result?.awarded), (true, 5));
      expect(sent(GameIds.chess).single.success, isTrue);
      won.dispose();
    });
  });

  test('gönderim başarısızsa "Tekrar dene" aynı oyunu aynı kimlikle gönderir; yeni oyun eski yanıtı düşürür', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = MathSprintViewModel(records: records, repository: repo, threshold: 5, random: math.Random(1))..start();
    vm.advance(const Duration(seconds: 1));
    vm.advance(const Duration(seconds: 1));
    vm.advance(const Duration(seconds: 1));
    for (var i = 0; i < 5; i++) {
      vm.answer(vm.question!.answer);
    }
    vm.advance(const Duration(seconds: 61));
    await settle();
    expect((vm.submitFailed, vm.submitting), (true, false));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    await vm.retrySubmit();
    expect((vm.submitFailed, vm.result?.awarded), (false, 5));
    final both = sent(GameIds.mathSprint);
    expect(both.map((f) => f.sessionId).toSet(), hasLength(1));
    vm.start();
    expect(vm.result, isNull);
    vm.dispose();
  });

  group('hedef satırı', () {
    Game paid(String id, GameKind kind) => Game(id: id, title: id, kind: kind, reward: 5, playsPerDay: 1, playsLeft: 1);
    Widget viewOf(String id, {bool reward = true}) {
      Game g(GameKind k) => reward ? paid(id, k) : paid(id, k).copyWith(reward: 0);
      return switch (id) {
        GameIds.speedTap => SpeedTapView(game: g(GameKind.speedTap), records: records, repository: repo, store: store),
        GameIds.mathSprint => MathSprintView(game: g(GameKind.mathSprint), records: records, repository: repo, store: store),
        GameIds.memory => MemoryGameView(game: g(GameKind.memory), repository: repo, store: store),
        GameIds.merge2048 => MergeView(game: g(GameKind.merge2048), records: records, repository: repo, store: store),
        _ => ChessView(game: g(GameKind.chess), records: records, repository: repo, store: store, engine: (_) async => null),
      };
    }

    const lines = {
      GameIds.speedTap: 'En çok 45 saniyede bitir, +5 BUAN',
      GameIds.mathSprint: 'En az 12 doğru yap, +5 BUAN',
      GameIds.memory: 'En çok 12 hamlede bitir, +5 BUAN',
      GameIds.chess: 'Telefonu yen, +5 BUAN',
    };

    Future<void> pump(WidgetTester t, Widget w, {Size size = const Size(360, 760), double scale = 1, Locale locale = const Locale('tr'), bool dark = false}) async {
      setScreen(t, size);
      await t.pumpWidget(frameTestApp(w, scale: scale, locale: locale, dark: dark, reduceMotion: true));
      await t.pump(const Duration(milliseconds: 500));
    }

    for (final MapEntry(key: id, value: line) in lines.entries) {
      testWidgets('$id: "$line"; puansızsa ya da bugün alındıysa satır yok', (t) async {
        final sem = t.ensureSemantics();
        await pump(t, viewOf(id));
        expect(find.byType(GameGoalLine), findsOneWidget);
        expect(find.bySemanticsLabel(line), findsOneWidget);
        await t.pumpWidget(const SizedBox());

        await pump(t, viewOf(id, reward: false));
        expect(find.byType(GameGoalLine), findsNothing);
        await t.pumpWidget(const SizedBox());

        final day = GameDayController(store);
        await t.runAsync(() => day.markClaimed(id));
        sl.registerSingleton<GameDayController>(day);
        await pump(t, viewOf(id));
        expect(find.byType(GameGoalLine), findsNothing);
        await t.pumpWidget(const SizedBox());
        sem.dispose();
      });
    }

    testWidgets('Satranç: iki kişi seçilince satır kalkar', (t) async {
      await pump(t, viewOf(GameIds.chess));
      await t.tap(find.text('İki kişi'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(GameGoalLine), findsNothing);
    });

    testWidgets('2048: hedef → karo yapılınca kazanılan puan', (t) async {
      await t.runAsync(() => store.writeJson(MergeViewModel.storeKey, {'cells': [128, 128, ...List.filled(14, 0)], 'score': 0}));
      await pump(t, viewOf(GameIds.merge2048));
      expect(find.text('256 karosunu yap: +5 BUAN'), findsOneWidget);
      await t.drag(find.byType(MergeBoardView), const Offset(-120, 0));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('256 karosu tamam: +5 BUAN kazandın'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    for (final id in [...lines.keys, GameIds.merge2048]) {
      testWidgets('320 px, yazı 2.0, Almanca ve Türkçe: $id taşmaz', (t) async {
        for (final (locale, dark) in [(const Locale('de'), true), (const Locale('tr'), false)]) {
          await pump(t, viewOf(id), size: const Size(320, 568), scale: 2, locale: locale, dark: dark);
          expect(t.takeException(), isNull, reason: '$locale');
          await t.pumpWidget(const SizedBox());
        }
      });
    }
  });
}
