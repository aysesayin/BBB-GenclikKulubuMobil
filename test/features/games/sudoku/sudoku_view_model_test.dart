import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/data/sudoku_generator.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/data/sudoku_rules.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/view_model/sudoku_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Temel ızgaradan dört boş kare: (0,1)=2, (1,2)=6, (3,2)=1, (5,5)=5.
const _blanks = [1, 8, 20, 35];

SudokuPuzzle _puzzle() {
  final solution = SudokuGenerator.baseGrid();
  final givens = List.of(solution);
  for (final i in _blanks) {
    givens[i] = 0;
  }
  return SudokuPuzzle(solution: solution, givens: givens);
}

void main() {
  late _Repo repo;
  late CacheStore store;
  late DateTime now;
  late List<int> days;
  final solution = SudokuGenerator.baseGrid();

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    repo = _Repo();
    now = DateTime(2026, 12, 17, 10);
    days = [];
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 40)));
  });

  SudokuViewModel make() => SudokuViewModel(
    repo,
    store,
    clock: () => now,
    puzzleFor: (d) {
      days.add(d);
      return _puzzle();
    },
  );

  String keyOf(DateTime d) => '${SudokuViewModel.storagePrefixValue}${dayKeyOf(d)}';

  Future<void> put(SudokuViewModel vm, int i, int digit) async {
    vm.select(i);
    await vm.input(digit);
  }

  Future<void> solve(SudokuViewModel vm) async {
    for (final i in _blanks) {
      await put(vm, i, solution[i]);
    }
  }

  test('açılışta günün bulmacası; ilk boş kare seçili, ipuçları dolu', () {
    final vm = make();
    expect(days, [dayNumberOf(now)]);
    expect(vm.selected, _blanks.first);
    expect(vm.filledCount, SudokuRules.cells - _blanks.length);
    expect(vm.isGiven(0), isTrue);
    expect(vm.valueAt(0), solution[0]);
    expect(vm.isGiven(1), isFalse);
    expect(vm.valueAt(1), 0);
    expect(vm.finished, isFalse);
    expect(vm.conflicts, isEmpty);
  });

  test('rakam yazma, çakışma ve düzeltme; ipucu karesine yazılmaz', () async {
    final vm = make();
    // (0,1)'e 1: satırdaki ipucu 1 ile çakışır; ikisi de işaretlenir.
    await put(vm, 1, 1);
    expect(vm.valueAt(1), 1);
    expect(vm.isConflict(1), isTrue);
    expect(vm.isConflict(0), isTrue);
    expect(vm.moves, 1);
    expect(vm.fixes, 0);
    // Doğrusu: çakışma kalkar, düzeltme sayılır.
    await vm.input(2);
    expect(vm.conflicts, isEmpty);
    expect(vm.fixes, 1);
    expect(vm.moves, 2);
    // Aynı rakam yeniden: değişiklik yok.
    await vm.input(2);
    expect(vm.moves, 2);
    // İpucu karesi: seçilir ama yazılmaz, silinmez.
    vm.select(0);
    expect(vm.selected, 0);
    await vm.input(5);
    await vm.erase();
    expect(vm.valueAt(0), solution[0]);
    expect(vm.moves, 2);
  });

  test('seçili kareye göre vurgu: akranlar ve aynı rakamlar', () async {
    final vm = make();
    vm.select(SudokuRules.indexOf(2, 2)); // ipucu 4
    expect(vm.isPeerOfSelected(SudokuRules.indexOf(2, 5)), isTrue);
    expect(vm.isPeerOfSelected(SudokuRules.indexOf(5, 2)), isTrue);
    expect(vm.isPeerOfSelected(SudokuRules.indexOf(3, 0)), isTrue); // aynı kutu
    expect(vm.isPeerOfSelected(SudokuRules.indexOf(4, 4)), isFalse);
    expect(vm.isPeerOfSelected(SudokuRules.indexOf(2, 2)), isFalse);
    for (var i = 0; i < SudokuRules.cells; i++) {
      final same = i != SudokuRules.indexOf(2, 2) && vm.valueAt(i) == 4;
      expect(vm.sameDigitAsSelected(i), same, reason: 'kare $i');
    }
  });

  test('not modu: not açılır / kapanır, dolu karede not yok; rakam yazılınca kare ve akran notları silinir', () async {
    final vm = make();
    vm.toggleNotesMode();
    expect(vm.notesMode, isTrue);
    vm.select(1);
    await vm.input(3);
    await vm.input(2);
    expect(vm.notesAt(1), [2, 3]);
    expect(vm.noteCount, 2);
    await vm.input(3);
    expect(vm.notesAt(1), [2]);
    expect(vm.noteCount, 2, reason: 'not kaldırmak sayılmaz');
    expect(vm.valueAt(1), 0);
    // Aynı satırdaki (0,5)? İpucu. Akran boş kare: (1,2) aynı kutu → 2 notu.
    vm.select(8);
    await vm.input(2);
    expect(vm.notesAt(8), [2]);
    // Not modu kapalı: (0,1)'e 2 yazılır; kendi notları ve akranındaki 2 notu silinir.
    vm
      ..toggleNotesMode()
      ..select(1);
    await vm.input(2);
    expect(vm.valueAt(1), 2);
    expect(vm.notesAt(1), isEmpty);
    expect(vm.notesAt(8), isEmpty);
    // Dolu kareye not yazılmaz.
    vm.toggleNotesMode();
    await vm.input(5);
    expect(vm.notesAt(1), isEmpty);
    expect(vm.valueAt(1), 2);
  });

  test('sil: önce rakam (düzeltme sayılır), rakam yoksa notlar', () async {
    final vm = make();
    await put(vm, 1, 4);
    await vm.erase();
    expect(vm.valueAt(1), 0);
    expect(vm.fixes, 1);
    vm.toggleNotesMode();
    await vm.input(5);
    expect(vm.notesAt(1), [5]);
    vm.toggleNotesMode();
    await vm.erase();
    expect(vm.notesAt(1), isEmpty);
    expect(vm.fixes, 1);
  });

  test('ızgara doğru dolunca kazanır: süre sabitlenir, repo.finish bir kez, sonra yazı yok', () async {
    final vm = make();
    now = now.add(const Duration(minutes: 3, seconds: 42));
    await solve(vm);
    expect(vm.finished, isTrue);
    expect(vm.finishedNow, isTrue);
    expect(vm.selected, isNull);
    expect(vm.elapsed, const Duration(minutes: 3, seconds: 42));
    expect(vm.result?.awarded, 40);
    final f = verify(() => repo.finish(GameIds.sudoku, captureAny())).captured.single as GameFinish;
    expect(f.sessionId, 'sudoku-${dayKeyOf(now)}');
    expect(f.durationMs, 222000);
    expect(f.moves, _blanks.length);
    expect(f.success, isTrue);
    expect(f.summary, 'Mini Sudoku · 3:42');
    now = now.add(const Duration(minutes: 1));
    expect(vm.elapsed, const Duration(minutes: 3, seconds: 42));
    vm.select(0);
    await vm.erase();
    expect(vm.valueAt(_blanks.last), solution[_blanks.last]);
    expect(store.readJson(keyOf(now)), containsPair('solved', true));
  });

  test('dolu ama çakışmalı ızgara kazanmaz', () async {
    final vm = make();
    for (final i in _blanks.take(3)) {
      await put(vm, i, solution[i]);
    }
    await put(vm, 35, 4); // satırda 4 var
    expect(vm.isFull, isTrue);
    expect(vm.conflicts, isNotEmpty);
    expect(vm.finished, isFalse);
    verifyNever(() => repo.finish(any(), any()));
    expect(vm.digitDone(4), isFalse);
    expect(vm.digitDone(6), isTrue);
  });

  test('kayıt ve yeniden açma: rakamlar, notlar, sayılar ve süre aynı gün geri gelir', () async {
    final vm = make();
    await put(vm, 1, 3);
    await vm.input(2);
    vm
      ..toggleNotesMode()
      ..select(8);
    await vm.input(6);
    now = now.add(const Duration(seconds: 50));
    vm.dispose(); // ekran kapandı: süre kaydedilir

    now = now.add(const Duration(hours: 2)); // kapalıyken süre işlemez
    final again = make();
    expect(again.valueAt(1), 2);
    expect(again.notesAt(8), [6]);
    expect(again.fixes, 1);
    expect(again.moves, 2);
    expect(again.noteCount, 1);
    expect(again.elapsed, const Duration(seconds: 50));
    expect(again.notesMode, isFalse);
    expect(again.selected, 8, reason: 'ilk boş kare');
    now = now.add(const Duration(seconds: 10));
    expect(again.elapsed, const Duration(seconds: 60));
  });

  test('süre arka planda durur, dönünce kaldığı yerden işler', () {
    final vm = make();
    now = now.add(const Duration(seconds: 30));
    vm.pauseClock();
    now = now.add(const Duration(minutes: 5));
    expect(vm.elapsed, const Duration(seconds: 30));
    vm.resumeClock();
    now = now.add(const Duration(seconds: 5));
    expect(vm.elapsed, const Duration(seconds: 35));
  });

  test('biten gün yeniden açılınca bitmiş gelir; sonuç gönderilmemişse yeniden gönderilir', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await solve(vm);
    expect(vm.submitFailed, isTrue);
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 40)));

    final again = make();
    expect(again.finished, isTrue);
    expect(again.finishedNow, isFalse);
    await pumpEventQueue();
    verify(() => repo.finish(GameIds.sudoku, any())).called(2);
    expect(again.result?.awarded, 40);
    await again.input(1);
    expect(again.moves, _blanks.length);
  });

  test('ertesi gün yeni bulmaca: dünün kaydı silinir', () async {
    final vm = make();
    await put(vm, 1, 2);
    final yesterday = now;
    now = now.add(const Duration(days: 1));
    vm.checkDay();
    expect(days, [dayNumberOf(yesterday), dayNumberOf(now)]);
    expect(vm.valueAt(1), 0);
    expect(vm.moves, 0);
    await pumpEventQueue();
    expect(store.readJson(keyOf(yesterday)), isNull);
  });

  test('ok tuşlarıyla seçim kenardan karşı kenara geçer', () {
    final vm = make()..select(0);
    vm.moveSelection(0, -1);
    expect(vm.selected, 5);
    vm.moveSelection(-1, 0);
    expect(vm.selected, 35);
    vm.moveSelection(1, 1);
    expect(vm.selected, 0);
  });
}
