import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/data/sprint_question.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/view_model/math_sprint_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sec = Duration(seconds: 1);

void main() {
  late GameRecords records;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    records = GameRecords(await CacheStore.create());
  });

  MathSprintViewModel make({int seed = 1}) {
    final vm = MathSprintViewModel(records: records, random: math.Random(seed));
    addTearDown(vm.dispose);
    return vm;
  }

  /// Başlatır ve 3-2-1'i geçer.
  MathSprintViewModel running({int seed = 1}) {
    final vm = make(seed: seed)..start();
    for (var i = 0; i < 3; i++) {
      vm.advance(_sec);
    }
    expect(vm.phase, SprintPhase.running);
    return vm;
  }

  int wrongOption(MathSprintViewModel vm) => vm.question!.options.firstWhere((o) => o != vm.question!.answer);

  test('başlangıç: hazır, rekor yok; Başla → 3-2-1, sonra 60 saniye ve ilk soru', () {
    final vm = make();
    expect(vm.phase, SprintPhase.ready);
    expect(vm.record, isNull);
    expect(vm.answer(3), isNull);

    var notified = 0;
    vm
      ..addListener(() => notified++)
      ..start();
    expect(vm.phase, SprintPhase.countdown);
    expect(vm.countdown, 3);
    expect(vm.question, isNull);
    expect(vm.remaining, MathSprintViewModel.defaultRunLength);
    expect(vm.secondsLeft, 60);
    expect(vm.progress.value, 1);

    vm.advance(const Duration(milliseconds: 400));
    expect(vm.countdown, 3);
    final before = notified;
    vm.advance(const Duration(milliseconds: 700));
    expect(vm.countdown, 2);
    expect(notified, before + 1);
    vm.advance(const Duration(milliseconds: 1950));
    expect(vm.phase, SprintPhase.running);
    expect(vm.question, isNotNull);
    expect(vm.level, SprintLevel.addSmall);
    // Geri sayım süreden yemez.
    expect(vm.remaining, MathSprintViewModel.defaultRunLength);
  });

  test('doğru: +1, seri artar, sıradaki soru hemen gelir', () {
    final vm = running();
    final first = vm.question!;
    expect(vm.answer(first.answer), isTrue);
    expect(vm.correct, 1);
    expect(vm.streak, 1);
    expect(vm.revealing, isFalse);
    expect(vm.question, isNot(same(first)));
    expect(vm.question!.sameAs(first), isFalse);
    expect(vm.answer(vm.question!.answer), isTrue);
    expect(vm.streak, 2);
    expect(vm.bestStreak, 2);
    expect(vm.accuracyPercent, 100);
  });

  test('yanlış: −3 sn, seri sıfırlanır, doğru cevap kısa süre gösterilir (dokunuş yok sayılır), sonra yeni soru', () {
    final vm = running();
    vm
      ..answer(vm.question!.answer)
      ..answer(vm.question!.answer);
    final q = vm.question!;
    final bad = wrongOption(vm);
    expect(vm.answer(bad), isFalse);
    expect(vm.wrong, 1);
    expect(vm.streak, 0);
    expect(vm.bestStreak, 2);
    expect(vm.remaining, const Duration(seconds: 57));
    expect(vm.penaltyVisible, isTrue);
    expect(vm.revealing, isTrue);
    expect(vm.picked, bad);
    expect(vm.question, same(q));
    // Gösterim sırasında dokunuş sayılmaz.
    expect(vm.answer(q.answer), isNull);
    expect(vm.correct, 2);

    vm.advance(const Duration(milliseconds: 600));
    expect(vm.revealing, isTrue);
    vm.advance(const Duration(milliseconds: 150));
    expect(vm.revealing, isFalse);
    expect(vm.picked, isNull);
    expect(vm.question, isNot(same(q)));
    expect(vm.penaltyVisible, isTrue);
    vm.advance(const Duration(milliseconds: 200));
    expect(vm.penaltyVisible, isFalse);
    expect(vm.accuracyPercent, 67);
  });

  test('zorluk doğru sayısıyla artar: 5 doğrudan sonra 100’e kadar, 10’dan sonra çarpım tablosu', () {
    final vm = running();
    for (var i = 0; i < 5; i++) {
      vm.answer(vm.question!.answer);
    }
    expect(vm.level, SprintLevel.addLarge);
    expect(vm.question!.level, SprintLevel.addLarge);
    for (var i = 0; i < 5; i++) {
      vm.answer(vm.question!.answer);
    }
    expect(vm.question!.level, SprintLevel.times);
    expect(vm.question!.op, SprintOp.mul);
  });

  test('son 10 saniye: hurry; süre dolunca biter, ilk rekor yazılır', () async {
    final vm = running();
    for (var i = 0; i < 7; i++) {
      vm.answer(vm.question!.answer);
    }
    for (var i = 0; i < 49; i++) {
      vm.advance(_sec);
    }
    expect(vm.secondsLeft, 11);
    expect(vm.hurry, isFalse);
    vm.advance(_sec);
    expect(vm.hurry, isTrue);
    expect(vm.progress.value, closeTo(10 / 60, 1e-9));
    for (var i = 0; i < 10; i++) {
      vm.advance(_sec);
    }
    expect(vm.phase, SprintPhase.finished);
    expect(vm.remaining, Duration.zero);
    expect(vm.progress.value, 0);
    expect(vm.newRecord, isTrue);
    expect(vm.previousBest, isNull);
    expect(vm.best, 7);
    // Bittikten sonra süre ve dokunuş işlemez.
    vm.advance(_sec);
    expect(vm.answer(1), isNull);
    await pumpEventQueue();
    expect(records.of(GameIds.mathSprint)?.best, 7);
    expect(records.of(GameIds.mathSprint)?.plays, 1);
    expect(vm.record, 7);
  });

  test(
    'rekoru geçemeyen oyun: yeni rekor değil, önceki rekor ve en iyi doğru; Tekrar oyna sayaçları sıfırlar',
    () async {
      await records.submit(GameIds.mathSprint, 12);
      final vm = running();
      vm.answer(vm.question!.answer);
      vm.answer(wrongOption(vm));
      for (var i = 0; i < 60; i++) {
        vm.advance(_sec);
      }
      expect(vm.phase, SprintPhase.finished);
      expect(vm.newRecord, isFalse);
      expect(vm.previousBest, 12);
      expect(vm.best, 12);
      expect(vm.correct, 1);
      expect(vm.wrong, 1);
      expect(vm.accuracyPercent, 50);
      await pumpEventQueue();
      expect(records.of(GameIds.mathSprint)?.best, 12);
      expect(records.of(GameIds.mathSprint)?.plays, 2);

      vm.start();
      expect(vm.phase, SprintPhase.countdown);
      expect((vm.correct, vm.wrong, vm.streak, vm.bestStreak), (0, 0, 0, 0));
      expect(vm.remaining, MathSprintViewModel.defaultRunLength);
      expect(vm.newRecord, isFalse);
    },
  );

  test('ceza süreyi bitirirse oyun hemen biter; hiç doğru yoksa rekor sayılmaz', () async {
    final vm = running();
    for (var i = 0; i < 58; i++) {
      vm.advance(_sec);
    }
    expect(vm.secondsLeft, 2);
    expect(vm.answer(wrongOption(vm)), isFalse);
    expect(vm.phase, SprintPhase.finished);
    expect(vm.revealing, isFalse);
    expect(vm.newRecord, isFalse);
    await pumpEventQueue();
    expect(vm.record, isNull, reason: '0 doğru rekor olarak gösterilmez');
  });

  test('duraklatma: süre durur; Devam et → 3-2-1, sonra aynı sorudan sürer', () {
    final vm = running();
    vm.advance(const Duration(seconds: 5));
    final q = vm.question;
    vm.pause();
    expect(vm.phase, SprintPhase.paused);
    expect(vm.pausedFrom, SprintPhase.running);
    expect(vm.ticking, isFalse);
    expect(vm.answer(q!.answer), isNull);
    vm.advance(const Duration(seconds: 30));
    expect(vm.remaining, const Duration(seconds: 55));

    vm.resume();
    expect(vm.phase, SprintPhase.countdown);
    expect(vm.countdown, 3);
    for (var i = 0; i < 3; i++) {
      vm.advance(_sec);
    }
    expect(vm.phase, SprintPhase.running);
    expect(vm.question, same(q));
    expect(vm.remaining, const Duration(seconds: 55));
  });

  test('geri sayımda duraklatma ve hazır / bitmiş ekranda pause / resume etkisiz', () {
    final vm = make()..pause();
    expect(vm.phase, SprintPhase.ready);
    vm
      ..resume()
      ..start()
      ..advance(_sec)
      ..pause();
    expect(vm.phase, SprintPhase.paused);
    expect(vm.pausedFrom, SprintPhase.countdown);
    vm.resume();
    expect(vm.countdown, 3);
    // Koşu sürerken Başla bir şey yapmaz.
    vm.start();
    expect(vm.phase, SprintPhase.countdown);
  });
}
