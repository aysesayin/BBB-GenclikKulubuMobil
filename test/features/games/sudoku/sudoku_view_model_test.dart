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

  SudokuViewModel make({int? threshold, SudokuPuzzle? puzzle}) => SudokuViewModel(
    repo,
    store,
    clock: () => now,
    threshold: threshold,
    puzzleFor: (d) {
      days.add(d);
      return puzzle ?? _puzzle();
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
    expect(vm.mistakes, 1);
    // Doğrusu: çakışma kalkar, düzeltme sayılır (hata sayısı geri gitmez).
    await vm.input(2);
    expect(vm.conflicts, isEmpty);
    expect(vm.fixes, 1);
    expect(vm.moves, 2);
    expect(vm.mistakes, 1);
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
    expect(vm.mistakes, 0);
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

  group('hatalı giriş ve "doğru" eşiği', () {
    test('yalnız yazıldığı anda çakışan rakam sayılır: not, silme, aynı rakam, doğru rakam sayılmaz', () async {
      final vm = make();
      // (0,1) boş; satırda 1 ipucu var → çakışma, hata 1.
      await put(vm, 1, 1);
      expect(vm.mistakes, 1);
      // Aynı rakam yeniden: değişiklik yok, sayılmaz.
      await vm.input(1);
      expect(vm.mistakes, 1);
      // Başka çakışan rakamla değiştirmek yeni bir hatalı giriş (satırda 3 ipucu var).
      await vm.input(3);
      expect(vm.mistakes, 2);
      // Silmek sayılmaz.
      await vm.erase();
      expect(vm.mistakes, 2);
      // Not modunda çakışan aday sayılmaz.
      vm.toggleNotesMode();
      await vm.input(1);
      expect(vm.notesAt(1), [1]);
      expect(vm.mistakes, 2);
      vm.toggleNotesMode();
      // Doğru rakam çakışmasız: sayılmaz.
      await put(vm, 1, 2);
      expect(vm.mistakes, 2);
      expect(vm.conflicts, isEmpty);
      // (1,2)'ye 2: aynı kutuda (0,1)=2 ve satırda ipucu 2 → çakışma, sayılır.
      await put(vm, 8, 2);
      expect(vm.isConflict(8), isTrue);
      expect(vm.mistakes, 3);
    });

    test('çözüme uymayan ama çakışmayan rakam sayılmaz (sayaç gizli ipucu vermez)', () async {
      // İlk iki satır boş: (0,0)'ın çözümü 1; 4 de sütunda / kutuda henüz yok → yanlış ama çakışmasız.
      final givens = List.of(solution);
      for (var i = 0; i < 2 * SudokuRules.size; i++) {
        givens[i] = 0;
      }
      final vm = make(puzzle: SudokuPuzzle(solution: solution, givens: givens));
      expect(solution[0], 1);
      await put(vm, 0, 4);
      expect(vm.conflicts, isEmpty);
      expect(vm.mistakes, 0);
      // Aynı satıra ikinci 4 → çakışma, sayılır.
      await put(vm, 5, 4);
      expect(vm.isConflict(5), isTrue);
      expect(vm.mistakes, 1);
    });

    test('eşik sınırı: hata sayısı eşiğe eşitse doğru, bir fazlası kaçtı', () async {
      Future<GameFinish> solveWith(int mistakes, int threshold) async {
        SharedPreferences.setMockInitialValues({});
        store = await CacheStore.create();
        clearInteractions(repo);
        final vm = make(threshold: threshold);
        for (var k = 0; k < mistakes; k++) {
          await put(vm, 1, k.isEven ? 1 : 3); // satırdaki ipucularla çakışır
        }
        await solve(vm);
        expect(vm.finished, isTrue);
        expect(vm.mistakes, mistakes);
        expect(vm.threshold, threshold);
        return verify(() => repo.finish(GameIds.sudoku, captureAny())).captured.single as GameFinish;
      }

      expect((await solveWith(1, 1)).success, isTrue);
      expect((await solveWith(2, 1)).success, isFalse);
      expect((await solveWith(0, 0)).success, isTrue);
      expect((await solveWith(1, 0)).success, isFalse);
    });

    test('kaçan gün de biter: sonuç gönderilir, success false; vm.success aynı', () async {
      final vm = make(threshold: 0);
      await put(vm, 1, 1);
      await solve(vm);
      expect(vm.finished, isTrue);
      expect(vm.success, isFalse);
      final f = verify(() => repo.finish(GameIds.sudoku, captureAny())).captured.single as GameFinish;
      expect(f.success, isFalse);
      expect(f.contentKey, isNull);
    });

    test('eşik verilmezse varsayılan 3; sınır dışı değer kırpılır', () {
      expect(make().threshold, 3);
      expect(make(threshold: 99).threshold, 20);
      expect(make(threshold: -4).threshold, 0);
    });

    test('hata sayısı kaydedilir; biten gün o günkü eşikle açılır (panel sonradan değişse de)', () async {
      final vm = make(threshold: 3);
      await put(vm, 1, 1);
      await put(vm, 1, 3);
      final half = make(threshold: 3);
      expect(half.mistakes, 2);

      await solve(vm);
      expect(vm.success, isTrue);
      final again = make(threshold: 1);
      expect(again.finished, isTrue);
      expect(again.mistakes, 2);
      expect(again.threshold, 3, reason: 'bitişteki eşik');
      expect(again.success, isTrue);

      // Başlanmamış ertesi gün yeni eşikle.
      now = now.add(const Duration(days: 1));
      again.checkDay();
      expect(again.threshold, 1);
      expect(again.mistakes, 0);
    });
  });
}
