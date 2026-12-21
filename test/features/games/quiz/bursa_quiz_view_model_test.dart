import 'dart:async';
import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/quiz_tour.dart';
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

  BursaQuizViewModel make({bool timed = true, bool tour = false, String language = 'tr'}) => BursaQuizViewModel(
    repo,
    timed: timed,
    tour: tour,
    language: language,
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

  group('canlı tur (puansız, sunucu denetler)', () {
    QuizTourQuestion q(int i) => QuizTourQuestion(
      id: 'soru-$i',
      text: 'Soru $i?',
      options: [for (final k in ['a', 'b', 'c', 'd']) QuizTourOption(id: 'sik-$i-$k', text: k.toUpperCase())],
    );
    QuizTour tourOf(int n, {String id = 'tur-1'}) => QuizTour(id: id, questions: [for (var i = 0; i < n; i++) q(i)]);
    const ok = QuizCheck(correct: true, correctOptionId: 'sik-0-c', explanation: 'Bilgi.');
    const wrong = QuizCheck(correct: false, correctOptionId: 'sik-0-c');

    void startWith(ApiResult<QuizTour> r) =>
        when(() => repo.startQuizTour(count: any(named: 'count'), language: any(named: 'language'))).thenAnswer((_) async => r);
    void checkWith(ApiResult<QuizCheck> Function() r) => when(
      () => repo.checkQuizAnswer(tourId: any(named: 'tourId'), questionId: any(named: 'questionId'), optionId: any(named: 'optionId')),
    ).thenAnswer((_) async => r());
    List<String> sentOptions() => verify(
      () => repo.checkQuizAnswer(tourId: 'tur-1', questionId: 'soru-0', optionId: captureAny(named: 'optionId')),
    ).captured.cast<String>();

    Future<BursaQuizViewModel> started({int n = 10}) async {
      startWith(Success(tourOf(n)));
      final vm = make(tour: true, language: 'en');
      await Future<void>.delayed(Duration.zero);
      return vm;
    }

    test('tur başlar: adet ve dil sunucuya gider; sorular ve şıklar sunucu sırasıyla, doğru şık bilinmez', () async {
      startWith(Success(tourOf(10)));
      final vm = make(tour: true, language: 'en');
      expect(vm.loading, isTrue);
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.startQuizTour(count: 10, language: 'en')).called(1);
      expect(vm.loading, isFalse);
      expect(vm.rounds.map((r) => r.question.id), [for (var i = 0; i < 10; i++) 'soru-$i']);
      expect(vm.round.options(en: true), ['A', 'B', 'C', 'D']);
      expect(vm.correctSlot, isNull);
    });

    test('şık kimliğiyle denetlenir; doğru → işaret, açıklama, skor uygulamada', () async {
      final vm = await started();
      checkWith(() => const Success(ok));
      vm.answer(2);
      expect(vm.canAnswer, isFalse, reason: 'denetim sürerken şıklar kilitli');
      expect(vm.checking, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(sentOptions(), ['sik-0-c']);
      expect(vm.answered, isTrue);
      expect(vm.isCorrect, isTrue);
      expect(vm.markOf(2), OptionMark.correct);
      expect(vm.info(en: true), 'Bilgi.');
      expect(vm.correctCount, 1);
    });

    test('yanlış: seçilen yanlış, doğru şık işaretli; açıklama yoksa bilgi kutusu yok', () async {
      final vm = await started();
      checkWith(() => const Success(wrong));
      vm.answer(0);
      await Future<void>.delayed(Duration.zero);
      expect(vm.isCorrect, isFalse);
      expect(vm.markOf(0), OptionMark.wrong);
      expect(vm.markOf(2), OptionMark.correct);
      expect(vm.info(en: false), isNull);
      expect(vm.correctCount, 0);
    });

    test('ağ hatası: şık kilitli kalır, yeniden gönder aynı sikId ile gider (sunucu aynı sonucu döner)', () async {
      final vm = await started();
      checkWith(() => const Failure(NetworkException()));
      vm.answer(1);
      await Future<void>.delayed(Duration.zero);
      expect(vm.problem, QuizProblem.network);
      expect(vm.answered, isFalse);
      expect(vm.picked, 1);
      vm.answer(3);
      expect(vm.picked, 1, reason: 'başka şık seçilemez');
      checkWith(() => const Success(wrong));
      await vm.resend();
      expect(sentOptions(), ['sik-0-b', 'sik-0-b']);
      expect(vm.answered, isTrue);
      expect(vm.problem, isNull);
    });

    test('409 zaten denetlendi: soru cevaplandı sayılır, doğru sayılmaz, ilerlenir', () async {
      final vm = await started();
      checkWith(() => const Failure(ConflictException(code: 'icerik.bilgi_yarismasi_zaten_denetlendi')));
      vm.answer(1);
      await Future<void>.delayed(Duration.zero);
      expect(vm.problem, QuizProblem.alreadyChecked);
      expect(vm.answered, isTrue);
      expect(vm.correctCount, 0);
      expect(vm.markOf(1), OptionMark.idle);
      await vm.next();
      expect(vm.index, 1);
      expect(vm.problem, isNull);
    });

    test('404 tur yok / 422 tur bitti ya da şık geçersiz: tur düşer, yeniden gönderilmez, "Yeni tur" yeni tur başlatır', () async {
      for (final e in const <AppException>[
        NotFoundException(code: 'icerik.bilgi_yarismasi_tur_yok'),
        ValidationException(code: 'icerik.bilgi_yarismasi_tur_bitti'),
        ValidationException(code: 'icerik.bilgi_yarismasi_sik_gecersiz'),
      ]) {
        reset(repo);
        final vm = await started();
        checkWith(() => Failure(e));
        vm.answer(0);
        await Future<void>.delayed(Duration.zero);
        expect(vm.problem, QuizProblem.tourLost, reason: e.code);
        await vm.resend();
        verify(() => repo.checkQuizAnswer(tourId: any(named: 'tourId'), questionId: any(named: 'questionId'), optionId: any(named: 'optionId')))
            .called(1);
        vm.restart();
        await Future<void>.delayed(Duration.zero);
        verify(() => repo.startQuizTour(count: 10, language: 'en')).called(2);
        expect(vm.problem, isNull);
        expect(vm.index, 0);
      }
    });

    test('503 kapalı: denetimde de oyun kapalı ekranı', () async {
      final vm = await started();
      checkWith(() => const Failure(MaintenanceException(code: 'icerik.bilgi_yarismasi_kapali')));
      vm.answer(0);
      await Future<void>.delayed(Duration.zero);
      expect(vm.unavailable, isTrue);
    });

    test('429 rate_limit: Retry-After dolana dek yeniden gönderilmez, sonra aynı şıkla gider', () async {
      final vm = await started();
      checkWith(() => const Failure(RateLimitException(code: 'rate_limit.asildi', retryAfterSeconds: 7)));
      vm.answer(3);
      await Future<void>.delayed(Duration.zero);
      expect(vm.problem, QuizProblem.rateLimited);
      expect(vm.retryInSeconds, 7);
      await vm.resend();
      now = now.add(const Duration(seconds: 7));
      expect(vm.retryInSeconds, 0);
      checkWith(() => const Success(ok));
      await vm.resend();
      expect(sentOptions(), ['sik-0-d', 'sik-0-d']);
      expect(vm.answered, isTrue);
    });

    test('başlatma: 503 → kapalı; boş tur → kapalı; günlük sınır ve ağ hatası → sorun ekranı', () async {
      startWith(const Failure(MaintenanceException(code: 'icerik.bilgi_yarismasi_kapali')));
      final closed = make(tour: true);
      await Future<void>.delayed(Duration.zero);
      expect(closed.unavailable, isTrue);
      expect(closed.startFailed, isFalse);
      expect(timers, isEmpty);

      startWith(Success(tourOf(0)));
      final empty = make(tour: true);
      await Future<void>.delayed(Duration.zero);
      expect(empty.unavailable, isTrue);

      startWith(const Failure(RateLimitException(code: 'icerik.bilgi_yarismasi_tur_siniri')));
      final daily = make(tour: true);
      await Future<void>.delayed(Duration.zero);
      expect(daily.startFailed, isTrue);
      expect(daily.problem, QuizProblem.dailyLimit);

      startWith(const Failure(NetworkException()));
      final offline = make(tour: true);
      await Future<void>.delayed(Duration.zero);
      expect(offline.startFailed, isTrue);
      expect(offline.problem, QuizProblem.network);
      startWith(Success(tourOf(10)));
      offline.restart();
      await Future<void>.delayed(Duration.zero);
      expect(offline.startFailed, isFalse);
      expect(offline.total, 10);
    });

    test('süre dolunca denetim gönderilmez: yanlış sayılır, doğru şık bilinmez', () async {
      final vm = await started();
      for (var s = 0; s < 15; s++) {
        timers.last.fire();
      }
      expect(vm.timedOut, isTrue);
      expect(vm.answered, isTrue);
      expect(vm.correctSlot, isNull);
      verifyNever(() => repo.checkQuizAnswer(tourId: any(named: 'tourId'), questionId: any(named: 'questionId'), optionId: any(named: 'optionId')));
    });

    test('havuz küçükse başarı eşiği orantılı', () async {
      final vm = await started(n: 5);
      expect(vm.total, 5);
      expect(vm.requiredCorrect, 3);
    });
  });
}
