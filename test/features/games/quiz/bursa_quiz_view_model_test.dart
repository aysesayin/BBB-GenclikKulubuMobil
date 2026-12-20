import 'dart:async';
import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/bursa_question.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/quiz/view_model/quiz_view_model.dart' show OptionMark;
import 'package:bbb_genclik_kulubu_app/features/games/quiz/view_model/bursa_quiz_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements GamesRepository {}

/// Elle ilerletilen saniyelik sayaç.
class _FakeTimer implements Timer {
  _FakeTimer(this._onTick);

  final void Function(Timer) _onTick;
  bool _active = true;
  int _ticks = 0;

  void fire() {
    if (!_active) return;
    _ticks++;
    _onTick(this);
  }

  @override
  void cancel() => _active = false;
  @override
  bool get isActive => _active;
  @override
  int get tick => _ticks;
}

void main() {
  late _Repo repo;
  late List<_FakeTimer> timers;
  late DateTime now;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));
  setUp(() {
    repo = _Repo();
    timers = [];
    now = DateTime(2026, 12, 7, 10);
  });

  BursaQuizViewModel make({bool timed = true, bool remote = false, bool bankFallback = true}) => BursaQuizViewModel(
    repo,
    timed: timed,
    remote: remote,
    bankFallback: bankFallback,
    random: math.Random(7),
    clock: () => now,
    periodic: (_, onTick) {
      final t = _FakeTimer(onTick);
      timers.add(t);
      return t;
    },
  );

  /// [correct] kadar soruyu doğru, kalanını yanlış cevaplayıp bitirir.
  Future<void> play(BursaQuizViewModel vm, int correct) async {
    for (var i = 0; i < vm.total; i++) {
      final slot = vm.round.correctSlot;
      vm.answer(i < correct ? slot : (slot + 1) % 4);
      now = now.add(const Duration(seconds: 3));
      await vm.next();
    }
  }

  test('10 soru, karışık şıklar, tekil sorular', () {
    final vm = make();
    expect(vm.total, 10);
    expect(vm.rounds.map((r) => r.question.id).toSet(), hasLength(10));
    for (final r in vm.rounds) {
      expect(r.order.toSet(), {0, 1, 2, 3});
      expect(r.options(en: false)[r.correctSlot], r.question.optionsTr[r.question.correct]);
    }
    expect(vm.secondsLeft, 15);
    expect(vm.sessionId, startsWith('quiz-${now.microsecondsSinceEpoch}-'));
  });

  test('cevap: doğru/yanlış işaretleri, sayaç durur, ikinci cevap yok sayılır', () {
    final vm = make();
    final right = vm.round.correctSlot;
    final wrong = (right + 1) % 4;
    vm.answer(wrong);
    expect(vm.answered, isTrue);
    expect(vm.isCorrect, isFalse);
    expect(vm.markOf(wrong), OptionMark.wrong);
    expect(vm.markOf(right), OptionMark.correct);
    expect(timers.single.isActive, isFalse);
    vm.answer(right);
    expect(vm.correctCount, 0);
  });

  test('süre dolması: yanlış sayılır, doğru şık gösterilir', () async {
    final vm = make();
    for (var s = 0; s < 14; s++) {
      timers.last.fire();
    }
    expect(vm.secondsLeft, 1);
    expect(vm.answered, isFalse);
    timers.last.fire();
    expect(vm.secondsLeft, 0);
    expect(vm.answered, isTrue);
    expect(vm.timedOut, isTrue);
    expect(vm.isCorrect, isFalse);
    expect(vm.picked, isNull);
    expect(vm.markOf(vm.round.correctSlot), OptionMark.correct);
    expect(vm.correctCount, 0);
    await vm.next();
    expect(vm.index, 1);
    expect(vm.secondsLeft, 15);
    expect(timers, hasLength(2));
    expect(timers.first.isActive, isFalse);
  });

  test('Kolay Mod: sayaç yok', () {
    final vm = make(timed: false);
    expect(vm.secondsLeft, isNull);
    expect(timers, isEmpty);
  });

  test('cevaplamadan ilerlenmez', () async {
    final vm = make();
    await vm.next();
    expect(vm.index, 0);
  });

  test('10 soru sonunda finish bir kez; 6 doğru başarı', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    final vm = make();
    final start = now;
    await play(vm, 6);
    expect(vm.finished, isTrue);
    expect(vm.success, isTrue);
    expect(vm.result!.awarded, 50);
    final f = verify(() => repo.finish(GameIds.quiz, captureAny())).captured.single as GameFinish;
    expect(f.score, 6);
    expect(f.moves, 10);
    expect(f.success, isTrue);
    expect(f.summary, 'Bilgi Yarışması · 6/10');
    expect(f.durationMs, now.difference(start).inMilliseconds);
    expect(f.sessionId, vm.sessionId);
    await vm.next();
    verifyNoMoreInteractions(repo);
  });

  test('5 doğru başarısız', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    final vm = make();
    await play(vm, 5);
    expect(vm.success, isFalse);
    final f = verify(() => repo.finish(any(), captureAny())).captured.single as GameFinish;
    expect(f.success, isFalse);
    expect(f.score, 5);
  });

  test('gönderim hatası → aynı oturumla yeniden dene', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await play(vm, 8);
    expect(vm.submitFailed, isTrue);
    expect(vm.result, isNull);
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    await vm.retrySubmit();
    expect(vm.submitFailed, isFalse);
    expect(vm.result!.awarded, 50);
    final calls = verify(() => repo.finish(any(), captureAny())).captured.cast<GameFinish>();
    expect(calls, hasLength(2));
    expect(calls.first.sessionId, calls.last.sessionId);
    await vm.retrySubmit();
    verifyNoMoreInteractions(repo);
  });

  test('tekrar oyna: yeni oturum, sıfır skor', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    final vm = make();
    await play(vm, 10);
    final old = vm.sessionId;
    now = now.add(const Duration(minutes: 1));
    vm.restart();
    expect(vm.finished, isFalse);
    expect(vm.index, 0);
    expect(vm.correctCount, 0);
    expect(vm.result, isNull);
    expect(vm.sessionId, isNot(old));
  });

  test('dispose sayacı durdurur', () {
    final vm = make();
    vm.dispose();
    expect(timers.single.isActive, isFalse);
  });

  group('sunucu havuzu', () {
    BursaQuestion q(int i) => BursaQuestion(
      id: 'srv-$i',
      textTr: 'Soru $i?',
      textEn: 'Soru $i?',
      optionsTr: const ['a', 'b', 'c', 'd'],
      optionsEn: const ['a', 'b', 'c', 'd'],
      correct: i % 4,
      infoTr: '',
      infoEn: '',
    );

    test('yeterli soru gelirse onlarla oynanır; dil sunucuya gider', () async {
      when(() => repo.quizQuestions(count: 10, language: 'en')).thenAnswer((_) async => Success([for (var i = 0; i < 10; i++) q(i)]));
      final vm = BursaQuizViewModel(repo, language: 'en', random: math.Random(1), clock: () => now, periodic: (_, t) => _FakeTimer(t));
      expect(vm.loading, isTrue);
      expect(vm.rounds, isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(vm.loading, isFalse);
      expect(vm.total, 10);
      expect(vm.rounds.every((r) => r.question.id.startsWith('srv-')), isTrue);
    });

    test('sunucunun sırası korunur (zorluk kolaydan zora): sorular karıştırılmaz', () async {
      when(() => repo.quizQuestions(count: 10, language: 'tr')).thenAnswer((_) async => Success([for (var i = 0; i < 10; i++) q(i)]));
      final vm = make(remote: true);
      await Future<void>.delayed(Duration.zero);
      expect(vm.rounds.map((r) => r.question.id), [for (var i = 0; i < 10; i++) 'srv-$i']);
    });

    test('hata ya da eksik soru → uygulamadaki banka', () async {
      when(() => repo.quizQuestions(count: 10, language: 'tr')).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = make(remote: true);
      await Future<void>.delayed(Duration.zero);
      expect(vm.total, 10);
      expect(vm.rounds.any((r) => r.question.id.startsWith('srv-')), isFalse);

      when(() => repo.quizQuestions(count: 10, language: 'tr')).thenAnswer((_) async => Success([q(1), q(2)]));
      final short = make(remote: true);
      await Future<void>.delayed(Duration.zero);
      expect(short.rounds.any((r) => r.question.id.startsWith('srv-')), isFalse);
    });

    test('canlı (bankFallback false): hata ya da eksik soruda gömülü banka yok, oyun kapalı', () async {
      when(() => repo.quizQuestions(count: 10, language: 'tr')).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = make(remote: true, bankFallback: false);
      await Future<void>.delayed(Duration.zero);
      expect(vm.loading, isFalse);
      expect(vm.unavailable, isTrue);
      expect(vm.rounds, isEmpty);
      expect(timers, isEmpty);

      when(() => repo.quizQuestions(count: 10, language: 'tr')).thenAnswer((_) async => Success([q(1), q(2)]));
      final short = make(remote: true, bankFallback: false);
      await Future<void>.delayed(Duration.zero);
      expect(short.unavailable, isTrue);
      expect(short.rounds, isEmpty);
    });

    test('canlı: yeterli soru gelirse oynanır, kapalı değil', () async {
      when(() => repo.quizQuestions(count: 10, language: 'tr')).thenAnswer((_) async => Success([for (var i = 0; i < 10; i++) q(i)]));
      final vm = make(remote: true, bankFallback: false);
      await Future<void>.delayed(Duration.zero);
      expect(vm.unavailable, isFalse);
      expect(vm.total, 10);
    });

    test('tekrar oyna yeni soru ister', () async {
      when(() => repo.quizQuestions(count: 10, language: 'tr')).thenAnswer((_) async => Success([for (var i = 0; i < 10; i++) q(i)]));
      final vm = make(remote: true);
      await Future<void>.delayed(Duration.zero);
      vm.restart();
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.quizQuestions(count: 10, language: 'tr')).called(2);
    });
  });
}
