import 'dart:async';
import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_engine.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/view_model/chess_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late CacheStore store;
  late GameRecords records;
  late List<ChessEngineRequest> asked;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    records = GameRecords(store);
    asked = [];
  });

  /// Telefon sırayla [replies]'ı oynar.
  ChessViewModel open([List<String> replies = const [], ChessEngine? engine]) {
    var i = 0;
    return ChessViewModel(
      store: store,
      records: records,
      engine:
          engine ??
          (r) async {
            asked.add(r);
            return i < replies.length ? replies[i++] : null;
          },
      random: math.Random(1),
      thinkTime: Duration.zero,
      resultDelay: const Duration(milliseconds: 1),
    );
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));
  int sq(String name) => ChessBoard.squareOf(name)!;

  /// "e2e4": önce taş, sonra kare.
  ChessTap play(ChessViewModel vm, String uci) {
    vm.tap(sq(uci.substring(0, 2)));
    return vm.tap(sq(uci.substring(2, 4)));
  }

  List<String> movesOf(ChessViewModel vm) => [for (final m in vm.game.moves) m.uci];

  test('dokunuş: taş seçilir, işaretli kareye oynanır; boş kare, yeniden dokunma seçimi kaldırır', () {
    final vm = open()
      ..selectMode(ChessMode.twoPlayers)
      ..start();
    expect(vm.tap(sq('e5')), ChessTap.ignored);
    expect(vm.tap(sq('e7')), ChessTap.ignored, reason: 'sıra beyazda');
    expect(vm.tap(sq('g1')), ChessTap.selected);
    expect(vm.targets, {sq('f3'), sq('h3')});
    expect(vm.tap(sq('g1')), ChessTap.cleared);
    vm.tap(sq('g1'));
    expect(vm.tap(sq('g5')), ChessTap.cleared);
    vm.tap(sq('g1'));
    expect(vm.tap(sq('e2')), ChessTap.selected, reason: 'başka kendi taşı seçimi taşır');
    expect(vm.tap(sq('e4')), ChessTap.moved);
    expect(vm.game.whiteToMove, isFalse);
    vm.dispose();
  });

  test('telefona karşı: hamleden sonra telefon oynar, düşünürken dokunuş alınmaz', () async {
    final vm = open(['e7e5'])
      ..selectLevel(ChessLevel.medium)
      ..start();
    play(vm, 'e2e4');
    expect(vm.thinking, isTrue);
    expect(vm.tap(sq('d2')), ChessTap.ignored);
    await settle();
    expect(movesOf(vm), ['e2e4', 'e7e5']);
    expect(vm.thinking, isFalse);
    expect(asked.single.level, ChessLevel.medium);
    vm.dispose();
  });

  test('verilmezse telefonun kendi araması çalışır (ayrı isolate)', () async {
    final vm = ChessViewModel(store: store, records: records, random: math.Random(1), thinkTime: Duration.zero)
      ..start();
    play(vm, 'e2e4');
    for (var i = 0; i < 400 && vm.thinking; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(vm.game.moves, hasLength(2));
    expect(vm.canPlay, isTrue);
    vm.dispose();
  });

  test('siyahı seçince telefon başlar, tahta döner', () async {
    final vm = open(['d2d4'])
      ..selectSide(ChessSide.black)
      ..start();
    expect((vm.humanWhite, vm.flipped), (false, true));
    await settle();
    expect(movesOf(vm), ['d2d4']);
    expect(vm.canUndo, isFalse, reason: 'geri alınacak kendi hamlesi yok');
    play(vm, 'd7d5');
    expect(vm.canUndo, isTrue);
    vm.dispose();
  });

  test('telefon yanıt veremez ya da geçersiz hamle verirse kurala uygun bir hamle oynanır', () async {
    for (final engine in <ChessEngine>[
      (_) async => throw StateError('isolate yok'),
      (_) async => 'a1a8',
      (_) async => null,
    ]) {
      final vm = open(const [], engine)..start();
      play(vm, 'e2e4');
      await settle();
      expect(vm.game.moves, hasLength(2));
      vm
        ..newGame()
        ..dispose();
    }
  });

  test(
    'geri al: telefona karşı iki yarım hamle, iki kişide bir; düşünürken alınınca geç gelen yanıt oynanmaz',
    () async {
      final vm = open(['e7e5'])..start();
      play(vm, 'e2e4');
      await settle();
      expect(vm.undo(), isTrue);
      expect(movesOf(vm), isEmpty);
      expect(vm.undo(), isFalse);
      vm.dispose();

      final reply = Completer<String?>();
      final slow = open(const [], (_) => reply.future)..start();
      play(slow, 'e2e4');
      expect(slow.undo(), isTrue);
      expect((slow.thinking, slow.canPlay), (false, true));
      reply.complete('e7e5');
      await settle();
      expect(movesOf(slow), isEmpty);
      slow
        ..newGame()
        ..dispose();

      final two = open()
        ..selectMode(ChessMode.twoPlayers)
        ..start();
      play(two, 'e2e4');
      play(two, 'e7e5');
      two.undo();
      expect(movesOf(two), ['e2e4']);
      two.dispose();
    },
  );

  test('galibiyet: sonuç, rekor (galibiyet) ve oyun sayısı; kayıttaki oyun silinir, seçimler kalır', () async {
    // Çoban matı.
    final vm = open(['e7e5', 'b8c6', 'g8f6'])
      ..selectLevel(ChessLevel.hard)
      ..start();
    for (final m in ['e2e4', 'd1h5', 'f1c4', 'h5f7']) {
      play(vm, m);
      await settle();
    }
    expect(vm.phase, ChessPhase.finished);
    expect((vm.game.outcome, vm.humanWon, vm.moveCount), (ChessOutcome.checkmate, true, 4));
    expect((vm.record!.best, vm.record!.plays), (1, 1));
    vm.dispose();

    final again = open();
    expect((again.phase, again.level), (ChessPhase.setup, ChessLevel.hard));
    again.dispose();
  });

  test('yenilgi: oyun sayılır, galibiyet artmaz; iki kişide kayıt tutulmaz', () async {
    // Aptal matı.
    final vm = open(['e7e5', 'd8h4'])..start();
    play(vm, 'f2f3');
    await settle();
    play(vm, 'g2g4');
    await settle();
    expect((vm.phase, vm.humanWon), (ChessPhase.finished, false));
    expect((vm.record!.best, vm.record!.plays), (0, 1));
    vm
      ..newGame()
      ..selectMode(ChessMode.twoPlayers)
      ..start();
    for (final m in ['f2f3', 'e7e5', 'g2g4', 'd8h4']) {
      play(vm, m);
    }
    await settle();
    expect((vm.phase, vm.humanWon, vm.game.whiteWon), (ChessPhase.finished, null, false));
    expect(records.of(GameIds.chess)!.plays, 1);
    vm.dispose();
  });

  test('terfi: taş sorulur; vazgeçilirse piyon kalır, seçilen taş gelir', () async {
    final vm = open()
      ..selectMode(ChessMode.twoPlayers)
      ..start();
    for (final m in ['a2a4', 'b7b5', 'a4b5', 'a7a6', 'b5a6', 'h7h6', 'a6a7', 'h6h5']) {
      expect(play(vm, m), ChessTap.moved, reason: m);
    }
    expect(play(vm, 'a7b8'), ChessTap.promotion);
    expect(vm.promote(null), isFalse);
    expect(vm.game.board[sq('a7')], ChessPiece.pawn.code);
    expect(vm.tap(sq('b8')), ChessTap.promotion, reason: 'piyon seçili kalır');
    expect(vm.promote(ChessPiece.knight), isTrue);
    expect(vm.game.board[sq('b8')], ChessPiece.knight.code);
    expect(vm.promote(ChessPiece.queen), isFalse);
    vm.dispose();
  });

  test('süren oyun saklanır: hamleler, renk, çevrilmiş tahta; sıra telefondaysa düşünmeye başlar', () async {
    final vm = open(['e7e5'])..start();
    play(vm, 'e2e4');
    await settle();
    vm.flip();
    await settle();
    final again = open();
    expect((again.phase, again.flipped, again.humanWhite), (ChessPhase.playing, true, true));
    expect(movesOf(again), ['e2e4', 'e7e5']);
    expect(again.canPlay, isTrue);
    vm.dispose();
    again.dispose();

    await store.writeJson(ChessViewModel.storeKey, {
      'mode': 'phone',
      'level': 'easy',
      'side': 'white',
      'white': true,
      'moves': ['e2e4'],
    });
    final waiting = open(['c7c5']);
    expect(waiting.thinking, isTrue);
    await settle();
    expect(movesOf(waiting), ['e2e4', 'c7c5']);
    waiting.dispose();
  });

  test('bozuk kayıt: seçimler okunabildiği kadar, oyun baştan', () async {
    await store.writeJson(ChessViewModel.storeKey, {
      'mode': 'yok',
      'level': 7,
      'moves': ['e2e5'],
    });
    final vm = open();
    expect((vm.phase, vm.mode, vm.level), (ChessPhase.setup, ChessMode.phone, ChessLevel.easy));
    vm.dispose();
  });
}
