import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/speed_tap/speed_tap_format.dart';
import 'package:bbb_genclik_kulubu_app/features/games/speed_tap/view_model/speed_tap_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late CacheStore store;
  late GameRecords records;
  var now = Duration.zero;
  var seeds = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    records = GameRecords(store, clock: () => DateTime(2026, 12, 17, 10));
    now = Duration.zero;
    seeds = 0;
  });

  SpeedTapViewModel make({Duration penaltyFlash = const Duration(milliseconds: 5)}) => SpeedTapViewModel(
    records: records,
    clock: () => now,
    random: () => math.Random(seeds++),
    countdownStep: Duration.zero,
    penaltyFlash: penaltyFlash,
  );

  /// Geri sayımı geçirir (adımlar 0 ms).
  Future<void> begin(SpeedTapViewModel vm) async {
    vm.start();
    expect(vm.phase, SpeedTapPhase.countdown);
    await pumpEventQueue();
    expect(vm.phase, SpeedTapPhase.playing);
  }

  /// Sırayla 1–25; son dokunuştan önce saat [total]'e gelir. Kayıt yazılıp sonuç gelene dek bekler.
  Future<void> playThrough(SpeedTapViewModel vm, Duration total) async {
    for (var n = 1; n <= SpeedTapViewModel.count; n++) {
      if (n == SpeedTapViewModel.count) now += total;
      vm.tap(n);
    }
    await pumpEventQueue();
  }

  test('başta başlangıç kartı: kayıt yok, süre 0', () {
    final vm = make();
    expect(vm.phase, SpeedTapPhase.ready);
    expect(vm.record, isNull);
    expect(vm.elapsed, Duration.zero);
    expect(vm.interrupted, isFalse);
    vm.dispose();
  });

  test('her tur 1–25 tam ve karışık dizilir; her turda yeni karıştırıcı', () async {
    final vm = make();
    vm.start();
    final first = [...vm.board];
    expect(first.toSet(), {for (var i = 1; i <= 25; i++) i});
    expect(first, hasLength(25));
    expect(first, isNot(orderedEquals([for (var i = 1; i <= 25; i++) i])));
    expect(vm.countdown, SpeedTapViewModel.countdownFrom);
    vm.start();
    expect(seeds, 2);
    expect(vm.board.toSet(), first.toSet());
    expect(vm.board, isNot(orderedEquals(first)));
    vm.dispose();
  });

  test('geri sayım 3 → 2 → 1 → oyun; geri sayımda dokunuş sayılmaz', () async {
    final vm = SpeedTapViewModel(
      records: records,
      clock: () => now,
      random: () => math.Random(1),
      countdownStep: const Duration(milliseconds: 10),
    );
    final seen = <int>[];
    vm
      ..addListener(() => seen.add(vm.countdown))
      ..start();
    expect(vm.tap(1), SpeedTapOutcome.ignored);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(vm.phase, SpeedTapPhase.playing);
    expect(seen, [3, 2, 1, 0]);
    expect(vm.done, 0);
    vm.dispose();
  });

  test('doğru dokunuş sıradakini ilerletir, biten karo yok sayılır', () async {
    final vm = make();
    await begin(vm);
    expect(vm.tap(1), SpeedTapOutcome.correct);
    expect(vm.tap(2), SpeedTapOutcome.correct);
    expect(vm.next, 3);
    expect(vm.done, 2);
    expect(vm.isDone(1), isTrue);
    expect(vm.isDone(3), isFalse);
    expect(vm.tap(1), SpeedTapOutcome.ignored);
    expect(vm.mistakes, 0);
    vm.dispose();
  });

  test('yanlış dokunuş: hata +1, süreye 1 sn ceza, karo kısa süre kırmızı', () async {
    final vm = make(penaltyFlash: const Duration(milliseconds: 20));
    await begin(vm);
    now += const Duration(milliseconds: 1500);
    expect(vm.elapsed, const Duration(milliseconds: 1500));
    expect(vm.tap(7), SpeedTapOutcome.wrong);
    expect(vm.mistakes, 1);
    expect(vm.flashWrong, 7);
    expect(vm.next, 1);
    expect(vm.elapsed, const Duration(milliseconds: 2500));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(vm.flashWrong, isNull);
    vm.dispose();
  });

  test('25 bitince süre durur, rekor yazılır (ilk oyun = rekor), sonuç gelir', () async {
    final vm = make();
    await begin(vm);
    vm.tap(5); // 1 hata
    await playThrough(vm, const Duration(milliseconds: 18420));
    expect(vm.phase, SpeedTapPhase.finished);
    expect(vm.elapsed, const Duration(milliseconds: 19420));
    expect(vm.mistakes, 1);
    expect(vm.newRecord, isTrue);
    expect(vm.previousBest, isNull);
    final r = records.of(GameIds.speedTap)!;
    expect(r.best, 19420);
    expect(r.plays, 1);
    expect(r.lowerIsBetter, isTrue);
    // Bittikten sonra saat ilerlese de süre sabit, dokunuş sayılmaz.
    now += const Duration(seconds: 5);
    expect(vm.elapsed, const Duration(milliseconds: 19420));
    expect(vm.tap(1), SpeedTapOutcome.ignored);
    vm.dispose();
  });

  test('daha yavaş tur rekor değil; daha hızlısı yeni rekor', () async {
    final vm = make();
    await begin(vm);
    await playThrough(vm, const Duration(seconds: 20));
    expect(vm.newRecord, isTrue);

    await begin(vm);
    expect(vm.newRecord, isFalse);
    expect(vm.elapsed, Duration.zero);
    await playThrough(vm, const Duration(seconds: 22));
    expect(vm.newRecord, isFalse);
    expect(vm.previousBest, 20000);
    expect(records.of(GameIds.speedTap)!.best, 20000);
    expect(records.of(GameIds.speedTap)!.plays, 2);

    await begin(vm);
    await playThrough(vm, const Duration(milliseconds: 17500));
    expect(vm.newRecord, isTrue);
    expect(vm.previousBest, 20000);
    expect(records.of(GameIds.speedTap)!.best, 17500);
    expect(records.of(GameIds.speedTap)!.plays, 3);
    vm.dispose();
  });

  test('arka plana geçince süren tur iptal: başlangıç kartı, kayıt yazılmaz', () async {
    final vm = make();
    await begin(vm);
    vm
      ..tap(1)
      ..tap(9)
      ..cancelRun();
    expect(vm.phase, SpeedTapPhase.ready);
    expect(vm.interrupted, isTrue);
    expect(vm.done, 0);
    expect(vm.mistakes, 0);
    expect(vm.elapsed, Duration.zero);
    expect(vm.hasTimers, isFalse);
    expect(records.of(GameIds.speedTap), isNull);

    // Geri sayımda da iptal; yeni tur uyarıyı kaldırır.
    vm.start();
    expect(vm.interrupted, isFalse);
    vm.cancelRun();
    expect(vm.phase, SpeedTapPhase.ready);
    await pumpEventQueue();
    expect(vm.phase, SpeedTapPhase.ready, reason: 'iptal edilen geri sayım oyunu başlatmaz');
    vm.dispose();
  });

  test('başlangıç kartında ve sonuçta iptal hiçbir şey yapmaz', () async {
    final vm = make();
    vm.cancelRun();
    expect(vm.interrupted, isFalse);
    await begin(vm);
    await playThrough(vm, const Duration(seconds: 19));
    vm.cancelRun();
    expect(vm.phase, SpeedTapPhase.finished);
    expect(vm.interrupted, isFalse);
    vm.dispose();
  });

  test('ekrandan çıkınca zamanlayıcılar kapanır', () {
    final vm = make()..start();
    expect(vm.hasTimers, isTrue);
    vm.dispose();
    expect(vm.hasTimers, isFalse);
  });

  test('süre biçimi: salise, yerel ondalık ayracı, kesme', () {
    expect(SpeedTapFormat.millis(18421, 'tr'), '18,42');
    expect(SpeedTapFormat.millis(18429, 'tr'), '18,42');
    expect(SpeedTapFormat.millis(18421, 'en'), '18.42');
    expect(SpeedTapFormat.millis(5, 'tr'), '0,00');
    expect(SpeedTapFormat.millis(-40, 'tr'), '0,00');
    expect(SpeedTapFormat.duration(const Duration(seconds: 61, milliseconds: 70), 'tr'), '61,07');
  });
}
