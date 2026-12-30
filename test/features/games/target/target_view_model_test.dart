import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart' show dayKeyOf, dayNumberOf;
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/target/data/target_puzzle.dart';
import 'package:bbb_genclik_kulubu_app/features/games/target/view_model/target_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Yuvalar: 0→2, 1→3, 2→4, 3→5, 4→25, 5→100. Çözüm: 100 + 4 = 104, 104 × 3 = 312.
const _puzzle = TargetPuzzle(
  numbers: [2, 3, 4, 5, 25, 100],
  target: 312,
  solution: [TargetStep(100, TargetOp.add, 4, 104), TargetStep(104, TargetOp.multiply, 3, 312)],
);

void main() {
  late _Repo repo;
  late CacheStore store;
  var now = DateTime(2026, 12, 17, 10);
  final asked = <int>[];

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    repo = _Repo();
    now = DateTime(2026, 12, 17, 10);
    asked.clear();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 20)));
  });

  TargetViewModel make({bool real = false, int? threshold}) => TargetViewModel(
    repo,
    store,
    clock: () => now,
    threshold: threshold,
    puzzleOf: real
        ? null
        : (d) {
            asked.add(d);
            return _puzzle;
          },
  );

  String keyOf(DateTime d) => '${TargetViewModel.storagePrefixValue}${dayKeyOf(d)}';
  List<GameFinish> finishes() => verify(() => repo.finish(GameIds.target, captureAny())).captured.cast<GameFinish>();

  /// [a] yuvası, işlem, [b] yuvası.
  TargetTap play(TargetViewModel vm, int a, TargetOp op, int b) {
    vm.tapNumber(a);
    vm.chooseOp(op);
    return vm.tapNumber(b);
  }

  test('günün bulmacası gün numarasıyla kurulur; ızgara günün sayıları', () {
    final vm = make(real: true);
    final p = TargetPuzzle.ofDay(dayNumberOf(now));
    expect(vm.target, p.target);
    expect(vm.slots, p.numbers);
    expect(vm.puzzle.solution, p.solution);
    expect(vm.finished, isFalse);
    expect(make().target, 312);
    expect(asked, [dayNumberOf(now)]);
  });

  test('seçim: dokun seç, yeniden dokun bırak, işlem yokken başka sayı seçimi değiştirir', () {
    final vm = make();
    expect(vm.chooseOp(TargetOp.add), isFalse, reason: 'sayı seçilmeden işlem yok');
    expect(vm.op, isNull);
    expect(vm.tapNumber(5), TargetTap.selected);
    expect(vm.selected, 5);
    expect(vm.tapNumber(5), TargetTap.deselected);
    expect(vm.selected, isNull);
    vm.tapNumber(5);
    expect(vm.tapNumber(2), TargetTap.selected);
    expect(vm.selected, 2);
    expect(vm.chooseOp(TargetOp.add), isTrue);
    expect(vm.op, TargetOp.add);
    vm.chooseOp(TargetOp.multiply);
    expect(vm.op, TargetOp.multiply);
    vm.chooseOp(TargetOp.multiply);
    expect(vm.op, isNull, reason: 'aynı işleme yeniden dokunmak bırakır');
    expect(vm.tapNumber(-1), TargetTap.ignored);
    expect(vm.tapNumber(6), TargetTap.ignored);
  });

  test('birleştirme: iki sayı kalkar, sonuç ikincinin yerine gelir ve seçili kalır; adım kaydedilir', () async {
    final vm = make();
    expect(play(vm, 5, TargetOp.add, 2), TargetTap.combined);
    expect(vm.slots, [2, 3, 104, 5, 25, null]);
    expect(vm.selected, 2);
    expect(vm.op, isNull);
    expect(vm.steps, [const TargetStep(100, TargetOp.add, 4, 104)]);
    expect(vm.madeSlots, {2});
    expect(vm.lastInto, 2);
    expect(vm.nearest, 104);
    expect(vm.canUndo, isTrue);
    await vm.pending;
    expect(store.readJson(keyOf(now))?['moves'], [
      [5, TargetOp.add.index, 2],
    ]);
    // Boş yuvaya dokunuş yok sayılır.
    expect(vm.tapNumber(5), TargetTap.ignored);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('kural dışı: eksi, sıfır ve tam çıkmayan bölme yapılmaz; neden yazılır, seçim kalır, sonraki dokunuş siler', () {
    final vm = make();
    expect(play(vm, 0, TargetOp.subtract, 5), TargetTap.invalid);
    expect(vm.error, TargetRule.negative);
    expect(vm.invalidCount, 1);
    expect(vm.slots, _puzzle.numbers);
    expect(vm.selected, 0);
    expect(vm.op, TargetOp.subtract);

    vm.chooseOp(TargetOp.divide);
    expect(vm.error, isNull);
    expect(vm.tapNumber(4), TargetTap.invalid, reason: '2 ÷ 25');
    expect(vm.error, TargetRule.notWhole);
    expect(vm.invalidCount, 2);

    vm
      ..tapNumber(0) // seçimi bırak
      ..tapNumber(4);
    vm.chooseOp(TargetOp.divide);
    expect(vm.tapNumber(2), TargetTap.invalid, reason: '25 ÷ 4');
    expect(vm.error, TargetRule.notWhole);

    // 2 + 3 = 5, sonra 5 − 5 = 0.
    vm.tapNumber(4); // bırak
    expect(play(vm, 0, TargetOp.add, 1), TargetTap.combined);
    vm.chooseOp(TargetOp.subtract);
    expect(vm.tapNumber(3), TargetTap.invalid);
    expect(vm.error, TargetRule.zero);
    expect(vm.steps, hasLength(1));
  });

  test('Geri al son adımı, Baştan hepsini geri alır; seçim kalkar', () async {
    final vm = make();
    expect(vm.canUndo, isFalse);
    play(vm, 5, TargetOp.add, 2); // 104 (yuva 2)
    vm.chooseOp(TargetOp.multiply);
    vm.tapNumber(0); // 104 × 2 = 208 (yuva 0)
    expect(vm.slots, [208, 3, null, 5, 25, null]);

    vm.undo();
    expect(vm.slots, [2, 3, 104, 5, 25, null]);
    expect(vm.steps, hasLength(1));
    expect(vm.selected, isNull);
    expect(vm.op, isNull);

    vm.tapNumber(1);
    vm.restart();
    expect(vm.slots, _puzzle.numbers);
    expect(vm.steps, isEmpty);
    expect(vm.selected, isNull);
    expect(vm.canUndo, isFalse);
    await vm.pending;
    expect(store.readJson(keyOf(now))?['moves'], isEmpty);
    // Ulaşılan en yakın sayı geri almadan etkilenmez.
    expect(vm.closest, 208);
    expect(vm.nearest, 100);
  });

  test('hedefe ulaşınca kazanılır: süre, sonuç bir kez gönderilir (target-<gün>), sonra dokunuş yok', () async {
    final vm = make();
    play(vm, 5, TargetOp.add, 2);
    now = now.add(const Duration(seconds: 75));
    vm.chooseOp(TargetOp.multiply);
    expect(vm.tapNumber(1), TargetTap.won);
    expect(vm.won, isTrue);
    expect(vm.finished, isTrue);
    expect(vm.finishedNow, isTrue);
    expect(vm.selected, isNull);
    expect(vm.elapsed, const Duration(seconds: 75));
    expect(vm.canUndo, isFalse);
    await vm.pending;
    expect(vm.result?.awarded, 20);

    final f = finishes().single;
    expect(f.sessionId, 'target-2026-12-17');
    expect(f.success, isTrue);
    expect(f.moves, 2);
    expect(f.durationMs, 75000);
    expect(f.summary, 'Hedef Sayı · 312 · 2 adım');

    expect(vm.tapNumber(1), TargetTap.ignored);
    expect(vm.chooseOp(TargetOp.add), isFalse);
    vm.undo();
    expect(vm.steps, hasLength(2));
    await vm.giveUp();
    expect(vm.gaveUp, isFalse);
  });

  test('Pes et: gün kaybedilerek biter; en yakın ulaşılan sayı ve günün çözümü kalır', () async {
    final vm = make();
    play(vm, 5, TargetOp.multiply, 1); // 300 (12 uzak)
    vm.undo();
    expect(vm.nearest, 100);
    now = now.add(const Duration(minutes: 2));
    await vm.giveUp();
    expect(vm.finished, isTrue);
    expect(vm.gaveUp, isTrue);
    expect(vm.won, isFalse);
    expect(vm.closest, 300);
    expect(vm.puzzle.solution, _puzzle.solution);
    expect(vm.elapsed, const Duration(minutes: 2));

    final f = finishes().single;
    expect(f.success, isFalse);
    expect(f.score, 0);
    expect(f.summary, 'Hedef Sayı · 312 · en yakın 300');
    expect(vm.tapNumber(0), TargetTap.ignored);
  });

  test('kayıt: aynı gün yeniden açılınca kaldığı yerden; biten gün bitmiş açılır ve yeniden gönderilmez', () async {
    final vm = make();
    play(vm, 5, TargetOp.add, 2);
    await vm.pending;

    final again = make();
    expect(again.slots, [2, 3, 104, 5, 25, null]);
    expect(again.steps, vm.steps);
    expect(again.selected, isNull);
    expect(again.finished, isFalse);

    again.tapNumber(2);
    again.chooseOp(TargetOp.multiply);
    again.tapNumber(1);
    await again.pending;
    expect(finishes(), hasLength(1));

    final third = make();
    expect(third.finished, isTrue);
    expect(third.won, isTrue);
    expect(third.finishedNow, isFalse);
    expect(third.result?.awarded, 20);
    await third.pending;
    verifyNever(() => repo.finish(any(), any()));
  });

  test('gönderilemeyen bitmiş gün: yeniden açılış ve Tekrar dene aynı kimlikle yeniden gönderir', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.giveUp();
    expect(vm.submitFailed, isTrue);
    expect(vm.result, isNull);

    final reopened = make();
    expect(reopened.gaveUp, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(reopened.submitFailed, isTrue);

    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    await vm.retrySubmit();
    expect(vm.submitFailed, isFalse);
    expect(vm.result?.awarded, 5);
    expect([for (final f in finishes()) f.sessionId], List.filled(3, 'target-2026-12-17'));
  });

  test('bozuk kayıt: geçersiz adımdan sonrası yok sayılır', () async {
    await store.writeJson(keyOf(now), {
      'moves': [
        [5, TargetOp.add.index, 2],
        [0, TargetOp.subtract.index, 3], // 2 − 5: kural dışı
        [1, TargetOp.add.index, 3],
      ],
      'closest': 'x',
    });
    final vm = make();
    expect(vm.steps, [const TargetStep(100, TargetOp.add, 4, 104)]);
    expect(vm.closest, 104);

    await store.writeJson(keyOf(now), {'moves': 'bozuk', 'gaveUp': 1});
    final fresh = make();
    expect(fresh.slots, _puzzle.numbers);
    expect(fresh.finished, isFalse);
  });

  test('gün değişince yeni bulmaca; dünün kaydı silinir', () async {
    final vm = make();
    play(vm, 5, TargetOp.add, 2);
    await vm.pending;
    final yesterday = now;
    now = now.add(const Duration(days: 1));
    vm.checkDay();
    expect(vm.day, '2026-12-18');
    expect(vm.slots, _puzzle.numbers);
    expect(vm.steps, isEmpty);
    expect(asked, [dayNumberOf(yesterday), dayNumberOf(now)]);
    await Future<void>.delayed(Duration.zero);
    expect(store.readJson(keyOf(yesterday)), isNull);
  });

  group('"doğru" eşiği (hedefe en çok uzaklık) ve "… ile bitir"', () {
    /// 100 × 3 = 300 (yuva 1), 300 + 4 = 304 (yuva 2): hedefe 8 uzak.
    void reach304(TargetViewModel vm) {
      play(vm, 5, TargetOp.multiply, 1);
      vm.tapNumber(1); // seçimi bırak
      play(vm, 1, TargetOp.add, 2);
      expect(vm.closest, 304);
      expect(vm.distance, 8);
    }

    test('varsayılan 3: 8 uzaktaki sonuçla bitirilemez; panelde 0 ise yalnız tam hedef doğru', () async {
      expect(make(threshold: 0).threshold, 0);
      final vm = make();
      expect(vm.threshold, 3);
      reach304(vm);
      expect(vm.canSettle, isFalse);
      await vm.settle();
      expect(vm.finished, isFalse);
      verifyNever(() => repo.finish(any(), any()));
    });

    test('eşik sınırı: uzaklık eşiğe eşitse bitirilebilir, bir eksiğinde bitirilemez', () async {
      final eight = make(threshold: 8);
      reach304(eight);
      expect(eight.canSettle, isTrue);

      SharedPreferences.setMockInitialValues({});
      store = await CacheStore.create();
      final seven = make(threshold: 7);
      reach304(seven);
      expect(seven.canSettle, isFalse);
    });

    test('… ile bitir: gün doğru sayılarak biter; sonuç bir kez, success true; sonra oynanmaz', () async {
      final vm = make(threshold: 10);
      reach304(vm);
      now = now.add(const Duration(seconds: 40));
      await vm.settle();
      expect(vm.finished, isTrue);
      expect(vm.settled, isTrue);
      expect(vm.won, isFalse);
      expect(vm.success, isTrue);
      expect(vm.canSettle, isFalse);
      expect(vm.elapsed, const Duration(seconds: 40));
      final f = finishes().single;
      expect(f.success, isTrue);
      expect(f.score, 0);
      expect(f.summary, 'Hedef Sayı · 312 · en yakın 304');
      expect(f.contentKey, isNull);
      expect(vm.tapNumber(0), TargetTap.ignored);
      await vm.giveUp();
      expect(vm.gaveUp, isFalse);
    });

    test('en yakın sayı geri alınsa da günün en iyisi sayılır', () {
      final vm = make(threshold: 10);
      reach304(vm);
      vm
        ..undo()
        ..undo();
      expect(vm.nearest, 100);
      expect(vm.canSettle, isTrue);
    });

    test('pes etmek hiçbir eşikte doğru değil; tam isabet her eşikte doğru', () async {
      final vm = make(threshold: 10);
      reach304(vm);
      await vm.giveUp();
      expect(vm.success, isFalse);
      expect(finishes().single.success, isFalse);

      SharedPreferences.setMockInitialValues({});
      store = await CacheStore.create();
      clearInteractions(repo);
      final hit = make(threshold: 10);
      play(hit, 5, TargetOp.add, 2);
      hit.chooseOp(TargetOp.multiply);
      expect(hit.tapNumber(1), TargetTap.won);
      await hit.pending;
      expect(hit.success, isTrue);
      expect(finishes().single.success, isTrue);
    });

    test('kayıt: yakın bitirilen gün öyle açılır, o günkü eşikle; sınır dışı eşik kırpılır', () async {
      expect(make(threshold: 50).threshold, 10);
      expect(make(threshold: -3).threshold, 0);
      final vm = make(threshold: 10);
      reach304(vm);
      await vm.settle();
      final again = make(threshold: 0);
      expect(again.finished, isTrue);
      expect(again.settled, isTrue);
      expect(again.threshold, 10);
      expect(again.success, isTrue);
      await again.pending;
      expect(finishes(), hasLength(1));
    });
  });
}
