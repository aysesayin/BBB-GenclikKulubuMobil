import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/quiz.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/quiz/view_model/quiz_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements QuizRepository {}

const _opts = [QuizOption(id: 'a', label: '12'), QuizOption(id: 'b', label: '16'), QuizOption(id: 'c', label: '20')];
const _quiz = Quiz(
  id: 'qz',
  title: 'Bursa Bilgi',
  reward: 100,
  remainingThisWeek: 2,
  questions: [
    QuizQuestion(id: 'q1', text: '?', options: _opts),
    QuizQuestion(id: 'q2', text: '?', options: _opts),
  ],
);

/// Canlıdaki gibi: şık kimliği oturum sırası, soru başına puan yok, eşik ve sunucu penceresi var.
const _live = Quiz(
  id: 'bilgi-yarismasi',
  title: 'Bursa bilgi turu',
  reward: 15,
  timeLimitSec: 20,
  weeklyLimit: 2,
  remainingThisWeek: 2,
  maxAnswerSec: 42,
  passThreshold: 2,
  questions: [
    QuizQuestion(id: 'k1', text: 'Plaka?', options: [QuizOption(id: '0', label: '34'), QuizOption(id: '1', label: '16')]),
    QuizQuestion(id: 'k2', text: 'Başkent?', options: [QuizOption(id: '0', label: 'Bursa'), QuizOption(id: '1', label: 'Konya')]),
    QuizQuestion(id: 'k3', text: 'Dağ?', options: [QuizOption(id: '0', label: 'Uludağ'), QuizOption(id: '1', label: 'Erciyes')]),
  ],
);

void main() {
  late _Repo repo;
  late QuizViewModel vm;
  var t = DateTime(2026, 10, 16, 12);

  void answers(QuizAnswerResult Function(Invocation i) result) => when(
    () => repo.answer(
      any(),
      questionId: any(named: 'questionId'),
      optionId: any(named: 'optionId'),
      elapsedMs: any(named: 'elapsedMs'),
    ),
  ).thenAnswer((i) async => Success(result(i)));

  setUp(() {
    repo = _Repo();
    t = DateTime(2026, 10, 16, 12);
    vm = QuizViewModel(repo, clock: () => t);
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Success(_quiz));
    answers((_) => const QuizAnswerResult(correctOptionId: 'c'));
    when(() => repo.complete(any())).thenAnswer((_) async => const Success(QuizResult(awarded: 100)));
  });

  tearDown(() => vm.dispose());

  test('görev kodu depoya gider; doğru cevap → yeşil işaret, süre gönderilir', () async {
    vm = QuizViewModel(repo, taskId: 'bilgi-yarismasi', clock: () => t);
    await vm.load();
    verify(() => repo.active(taskId: 'bilgi-yarismasi')).called(1);
    t = t.add(const Duration(seconds: 4));
    await vm.answer('c');
    expect(vm.isCorrect, isTrue);
    expect(vm.markOf('c'), OptionMark.correct);
    expect(vm.markOf('a'), OptionMark.idle);
    expect(vm.correctCount, 1);
    verify(() => repo.answer('qz', questionId: 'q1', optionId: 'c', elapsedMs: 4000)).called(1);
  });

  test('yanlış cevap → kırmızı + doğru seçenek gösterilir', () async {
    await vm.load();
    await vm.answer('a');
    expect(vm.isCorrect, isFalse);
    expect(vm.markOf('a'), OptionMark.wrong);
    expect(vm.markOf('c'), OptionMark.correct);
    expect(vm.correctLabel, '20');
    expect(vm.correctCount, 0);
  });

  test('sunucunun correct alanı önceliklidir; sureAsildi süre doldu sayılır', () async {
    answers((_) => const QuizAnswerResult(correctOptionId: 'c', correct: false, timedOut: true));
    await vm.load();
    await vm.answer('c');
    expect(vm.isCorrect, isFalse);
    expect(vm.timedOut, isTrue, reason: 'sunucu penceresi aşıldı: "Süre doldu" metni');
  });

  test('süre dolunca seçimsiz gönderilir; ikinci cevap yok sayılır', () async {
    await vm.load();
    await vm.timeUp();
    expect(vm.timedOut, isTrue);
    expect(vm.answered, isTrue);
    await vm.answer('c');
    verify(() => repo.answer('qz', questionId: 'q1', optionId: null, elapsedMs: any(named: 'elapsedMs'))).called(1);
    verifyNever(() => repo.answer(any(), questionId: any(named: 'questionId'), optionId: 'c', elapsedMs: any(named: 'elapsedMs')));
  });

  test('sonraki soru; son soruda bitiş sunucuya gider, sonuç ve liste olayı', () async {
    await vm.load();
    await vm.next();
    expect(vm.index, 0, reason: 'cevaplanmadan geçilmez');
    await vm.answer('c');
    await vm.next();
    expect(vm.index, 1);
    expect(vm.answered, isFalse);
    expect(vm.isLast, isTrue);
    verifyNever(() => repo.complete(any()));
    final events = BuanTaskEvents.changes.value;
    await vm.answer('c');
    await vm.next();
    verify(() => repo.complete('qz')).called(1);
    expect(vm.finished, isTrue);
    expect(BuanTaskEvents.changes.value, events + 1, reason: 'puan ve dönem hakkı değişti');
    expect(vm.resultCorrect, 2);
    expect(vm.resultTotal, 2);
    expect(vm.passed, isTrue, reason: 'eşik yoksa (mock) geçti sayılır');
    expect(vm.awardedTotal, 100);
    expect(vm.remainingAfter, 1);
  });

  test('canlı: soru başına puan yok; eşik geçildi → sunucunun sayısı ve tutarı', () async {
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Success(_live));
    answers((_) => const QuizAnswerResult(correctOptionId: '1', correct: true));
    when(() => repo.complete(any())).thenAnswer(
      (_) async => const Success(QuizResult(correct: 3, total: 3, passThreshold: 2, passed: true, awarded: 15)),
    );
    final events = BuanTaskEvents.changes.value;
    await vm.load();
    for (var i = 0; i < 3; i++) {
      await vm.answer('1');
      expect(BuanTaskEvents.changes.value, events, reason: 'cevapta puan yok');
      await vm.next();
    }
    expect(vm.finished, isTrue);
    expect(vm.awardedTotal, 15);
    expect(vm.pendingPoints, isFalse);
    expect(vm.remainingAfter, 1);
  });

  test('canlı: eşik geçilmedi → puan yok, hak tüketilmez; yeniden başlatma yeni yarışma ister', () async {
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Success(_live));
    answers((_) => const QuizAnswerResult(correctOptionId: '1', correct: false));
    when(() => repo.complete(any())).thenAnswer(
      (_) async => const Success(QuizResult(correct: 1, total: 3, passThreshold: 2, passed: false)),
    );
    await vm.load();
    for (var i = 0; i < 3; i++) {
      await vm.answer('0');
      await vm.next();
    }
    expect(vm.finished, isTrue);
    expect(vm.passed, isFalse);
    expect(vm.resultCorrect, 1, reason: 'sunucunun saydığı');
    expect(vm.awardedTotal, 0);
    expect(vm.remainingAfter, 2, reason: 'geçemeyen deneme hak tüketmez');

    await vm.load();
    expect(vm.finished, isFalse);
    expect(vm.index, 0);
    expect(vm.summary, isNull);
    verify(() => repo.active(taskId: any(named: 'taskId'))).called(2);
  });

  test('mock: sonuçta geçiş bilgisi yoksa eşikten hesaplanır', () async {
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => Success(_quiz.copyWith(passThreshold: 2)));
    await vm.load();
    await vm.answer('a');
    await vm.next();
    await vm.answer('c');
    await vm.next();
    expect(vm.passed, isFalse, reason: '1 / 2 doğru, eşik 2');
    expect(vm.awardedTotal, 0);
  });

  test('geçti ama puan yazılamadı → bekliyor', () async {
    when(() => repo.complete(any())).thenAnswer((_) async => const Success(QuizResult(passed: true, pending: true)));
    await vm.load();
    await vm.answer('c');
    await vm.next();
    await vm.answer('c');
    await vm.next();
    expect(vm.pendingPoints, isTrue);
    expect(vm.awardedTotal, 0);
  });

  test('bitiş ağ hatası: sonuç yok, hata bildirilir, yeniden denenebilir', () async {
    when(() => repo.complete(any())).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    await vm.answer('c');
    await vm.next();
    await vm.answer('c');
    await vm.next();
    expect(vm.finished, isFalse);
    expect(vm.error, isA<NetworkException>());
    expect(vm.completing, isFalse);
    vm.clearError();
    when(() => repo.complete(any())).thenAnswer((_) async => const Success(QuizResult(awarded: 100)));
    await vm.next();
    expect(vm.finished, isTrue);
  });

  test('oturum düştü (süre doldu / geçersiz): cevap da bitiş de "yeniden başlat" hâline geçer', () async {
    when(
      () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
    ).thenAnswer((_) async => const Failure(ValidationException(code: QuizCodes.expired)));
    await vm.load();
    await vm.answer('c');
    expect(vm.sessionLost?.code, QuizCodes.expired);
    expect(vm.error, isNull, reason: 'bildirim değil, ekran hâli');
    await vm.answer('a');
    verify(() => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs'))).called(1);

    await vm.load();
    expect(vm.sessionLost, isNull);
    answers((_) => const QuizAnswerResult(correctOptionId: 'c'));
    when(() => repo.complete(any())).thenAnswer((_) async => const Failure(ValidationException(code: QuizCodes.invalid)));
    await vm.answer('c');
    await vm.next();
    await vm.answer('c');
    await vm.next();
    expect(vm.sessionLost?.code, QuizCodes.invalid);
    expect(vm.finished, isFalse);
  });

  group('gönderim başarısız (sunucu cevabı yazmış olabilir)', () {
    void answerFails(AppException e) => when(
      () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
    ).thenAnswer((_) async => Failure(e));

    test('ağ hatası: seçim korunur, şıklar kilitli; başka şık değil aynı seçim aynı süreyle yeniden gider', () async {
      answerFails(const NetworkException());
      await vm.load();
      t = t.add(const Duration(seconds: 4));
      await vm.answer('a');
      expect(vm.answered, isFalse);
      expect(vm.picked, 'a', reason: 'gönderilen seçim görünür');
      expect(vm.optionsLocked, isTrue);
      expect(vm.awaitingRetry, isTrue);
      expect(vm.error, isA<NetworkException>());

      // Başarısız istek ve bekleme süresi sayılmaz: yeniden gönderim seçim anındaki süreyle gider.
      t = t.add(const Duration(seconds: 25));
      answers((_) => const QuizAnswerResult(correctOptionId: 'c'));
      await vm.answer('b');
      verifyNever(() => repo.answer(any(), questionId: any(named: 'questionId'), optionId: 'b', elapsedMs: any(named: 'elapsedMs')));
      verify(() => repo.answer('qz', questionId: 'q1', optionId: 'a', elapsedMs: 4000)).called(2);
      expect(vm.answered, isTrue);
      expect(vm.markOf('a'), OptionMark.wrong);
      expect(vm.awaitingRetry, isFalse);
    });

    test('süre doldu → ağ hatası: sayaç yeniden tetiklemez; yeniden gönder seçimsiz gider', () async {
      answerFails(const NetworkException());
      await vm.load();
      t = t.add(const Duration(seconds: 15));
      await vm.timeUp();
      expect(vm.awaitingRetry, isTrue);
      expect(vm.timedOut, isTrue);
      await vm.timeUp();
      verify(() => repo.answer('qz', questionId: 'q1', optionId: null, elapsedMs: 15000)).called(1);

      answers((_) => const QuizAnswerResult(correctOptionId: 'c'));
      t = t.add(const Duration(seconds: 20));
      await vm.retrySubmit();
      verify(() => repo.answer('qz', questionId: 'q1', optionId: null, elapsedMs: 15000)).called(1);
      expect(vm.answered, isTrue);
      expect(vm.timedOut, isTrue);
    });

    test('409 zaten cevaplandı: saklanan seçim bir kez daha gider; kayıtlıysa sonucu gelir', () async {
      var calls = 0;
      when(
        () => repo.answer(any(), questionId: any(named: 'questionId'), optionId: any(named: 'optionId'), elapsedMs: any(named: 'elapsedMs')),
      ).thenAnswer(
        (_) async => switch (++calls) {
          1 => const Failure(NetworkException()),
          2 => const Failure(ConflictException(code: QuizCodes.alreadyAnswered)),
          _ => const Success(QuizAnswerResult(correctOptionId: 'a', correct: true)),
        },
      );
      await vm.load();
      await vm.answer('a');
      await vm.retrySubmit();
      expect(calls, 3);
      verify(() => repo.answer('qz', questionId: 'q1', optionId: 'a', elapsedMs: any(named: 'elapsedMs'))).called(3);
      expect(vm.answered, isTrue);
      expect(vm.isCorrect, isTrue);
      expect(vm.answeredUnknown, isFalse);
    });

    test('409 sürerse soru "cevaplandı, sonucu bilinmiyor" sayılır ve ilerlenir; bildirim çıkmaz', () async {
      answerFails(const ConflictException(code: QuizCodes.alreadyAnswered));
      await vm.load();
      await vm.answer('b');
      verify(() => repo.answer('qz', questionId: 'q1', optionId: 'b', elapsedMs: any(named: 'elapsedMs'))).called(2);
      expect(vm.answered, isTrue);
      expect(vm.answeredUnknown, isTrue);
      expect(vm.isCorrect, isFalse);
      expect(vm.markOf('b'), OptionMark.idle, reason: 'doğru şık bilinmiyor');
      expect(vm.error, isNull);
      expect(vm.correctCount, 0);
      await vm.next();
      expect(vm.index, 1);
      expect(vm.answeredUnknown, isFalse);
      expect(vm.optionsLocked, isFalse);
    });

    test('503 yarışma kapalı: "Yarışmayı bitir" tamamlamayı çağırır ve sonucu gösterir', () async {
      answerFails(const MaintenanceException(code: QuizCodes.closed));
      when(() => repo.complete(any())).thenAnswer((_) async => const Success(QuizResult(correct: 0, total: 2, passed: false)));
      await vm.load();
      await vm.answer('a');
      expect(vm.canFinishEarly, isTrue);
      expect(vm.awaitingRetry, isTrue);
      expect(vm.error, isNull, reason: 'neden ekranda yazar');
      verifyNever(() => repo.complete(any()));
      await vm.finishNow();
      verify(() => repo.complete('qz')).called(1);
      expect(vm.finished, isTrue);
      expect(vm.passed, isFalse);
      expect(vm.resultTotal, 2);
    });

    test('ağ hatasında yarışma bitirilemez (yalnız 503 kapalıda)', () async {
      answerFails(const NetworkException());
      await vm.load();
      await vm.answer('a');
      expect(vm.canFinishEarly, isFalse);
      await vm.finishNow();
      verifyNever(() => repo.complete(any()));
    });
  });

  group('bitiş arka planda (son cevapla) başlar', () {
    test('son cevapta tamamlama hemen gider; "Sonuçları gör" yeniden istemez', () async {
      await vm.load();
      await vm.answer('c');
      await vm.next();
      verifyNever(() => repo.complete(any()));
      await vm.answer('c');
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.complete('qz')).called(1);
      expect(vm.finished, isFalse, reason: 'sonuç düğmeyle gösterilir');
      await vm.next();
      expect(vm.finished, isTrue);
      verifyNever(() => repo.complete(any()));
    });

    test('son soru cevaplanıp "Sonuçları gör"e basılmadan çıkılırsa tamamlama bir kez gider, liste yenilenir', () async {
      final leaving = QuizViewModel(repo, clock: () => t);
      final events = BuanTaskEvents.changes.value;
      await leaving.load();
      await leaving.answer('c');
      await leaving.next();
      await leaving.answer('c');
      leaving.dispose();
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.complete('qz')).called(1);
      expect(BuanTaskEvents.changes.value, events + 1);
    });

    test('arka plandaki tamamlama ağ hatası aldıysa çıkışta yeniden gönderilir', () async {
      when(() => repo.complete(any())).thenAnswer((_) async => const Failure(NetworkException()));
      final leaving = QuizViewModel(repo, clock: () => t);
      await leaving.load();
      await leaving.answer('c');
      await leaving.next();
      await leaving.answer('c');
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.complete('qz')).called(1);
      leaving.dispose();
      verify(() => repo.complete('qz')).called(1);
    });

    test('bütün sorular cevaplanmadan çıkılırsa tamamlama gönderilmez', () async {
      final leaving = QuizViewModel(repo, clock: () => t);
      await leaving.load();
      await leaving.answer('c');
      leaving.dispose();
      await Future<void>.delayed(Duration.zero);
      verifyNever(() => repo.complete(any()));
    });
  });

  test('hak kalmadıysa / quiz yoksa boş durum; kapanış nedeni saklanır', () async {
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Success(null));
    await vm.load();
    expect(vm.state, isA<ViewEmpty<Quiz?>>());
    final closed = Quiz(
      id: 'bilgi-yarismasi',
      title: 'Bursa bilgi turu',
      reward: 15,
      lock: BuanTaskLock.limit,
      availableAgainAt: DateTime(2026, 12, 14),
    );
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => Success(closed));
    await vm.load();
    expect(vm.state, isA<ViewEmpty<Quiz?>>());
    expect(vm.closed, closed);
  });

  test('canlıda yarışma görevi yok ("uç yok") → sayfa açık durmaz; ağ hatası öyle değil', () async {
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Failure(UnavailableException()));
    await vm.load();
    expect(vm.unavailable, isTrue);
    when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    expect(vm.unavailable, isFalse);
  });

  group('sayaç', () {
    test('mock: süre; ekran okuyucu / Kolay Mod iki katı', () async {
      await vm.load();
      expect(vm.questionSeconds(), 15);
      expect(vm.questionSeconds(extended: true), 30);
    });

    test('canlı: iki katı sunucunun üst sınırını aşmaz; sunucu penceresinden kalanla kısalır', () async {
      when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer(
        (_) async => const Success(Quiz(id: 'x', title: 'X', reward: 1, timeLimitSec: 25, maxAnswerSec: 42, remainingThisWeek: 1, questions: [
          QuizQuestion(id: 'k1', text: '?', options: [QuizOption(id: '0', label: 'a')]),
          QuizQuestion(id: 'k2', text: '?', options: [QuizOption(id: '0', label: 'a')]),
        ])),
      );
      answers((_) => const QuizAnswerResult(correctOptionId: '0'));
      await vm.load();
      expect(vm.questionSeconds(), 25);
      expect(vm.questionSeconds(extended: true), 42, reason: '50 sn değil, azamiCevapSaniye');
      await vm.answer('0');
      // Geri bildirimde 40 sn beklendi: pencere 42 + 15 − 40 = 17 sn kaldı.
      t = t.add(const Duration(seconds: 40));
      await vm.next();
      expect(vm.questionSeconds(), 17);
      expect(vm.questionSeconds(extended: true), 17);
    });

    test('canlı: sunucunun okuma payı (okumaPayiSaniye) varsa pencere ondan hesaplanır', () async {
      when(() => repo.active(taskId: any(named: 'taskId'))).thenAnswer(
        (_) async => const Success(
          Quiz(id: 'x', title: 'X', reward: 1, timeLimitSec: 25, maxAnswerSec: 42, readingAllowanceSec: 30, remainingThisWeek: 1, questions: [
            QuizQuestion(id: 'k1', text: '?', options: [QuizOption(id: '0', label: 'a')]),
            QuizQuestion(id: 'k2', text: '?', options: [QuizOption(id: '0', label: 'a')]),
          ]),
        ),
      );
      answers((_) => const QuizAnswerResult(correctOptionId: '0'));
      await vm.load();
      await vm.answer('0');
      t = t.add(const Duration(seconds: 40));
      await vm.next();
      // Pencere 42 + 30 − 40 = 32 sn: normal sayaç 25 sn, iki katı 32 sn'de kesilir (15 sn payla 17 olurdu).
      expect(vm.questionSeconds(), 25);
      expect(vm.questionSeconds(extended: true), 32);
    });
  });
}
