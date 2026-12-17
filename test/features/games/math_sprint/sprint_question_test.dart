import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/data/sprint_question.dart';
import 'package:flutter_test/flutter_test.dart';

/// İşlemin gerçek sonucu.
int _solve(SprintQuestion q) => switch (q.op) {
  SprintOp.add => q.a + q.b,
  SprintOp.sub => q.a - q.b,
  SprintOp.mul => q.a * q.b,
  SprintOp.div => q.a ~/ q.b,
};

/// Seviyenin sınırları içinde mi?
bool _inRange(SprintQuestion q) {
  bool add(int max) => q.a >= 1 && q.b >= 1 && q.a + q.b <= max;
  bool sub(int max) => q.a <= max && q.b >= 1 && q.a - q.b >= 1;
  bool mul(int maxA, int maxB) {
    final lo = math.min(q.a, q.b), hi = math.max(q.a, q.b);
    return lo >= 2 && hi <= math.max(maxA, maxB) && lo <= math.min(maxA, maxB);
  }

  bool div(int maxDivisor, int maxQuotient) =>
      q.b >= 2 && q.b <= maxDivisor && q.answer >= 2 && q.answer <= maxQuotient && q.a == q.b * q.answer;

  return switch ((q.level, q.op)) {
    (SprintLevel.addSmall, SprintOp.add) => add(20),
    (SprintLevel.addSmall, SprintOp.sub) => sub(20),
    (SprintLevel.addLarge, SprintOp.add) => add(100),
    (SprintLevel.addLarge, SprintOp.sub) => sub(100),
    (SprintLevel.times, SprintOp.mul) => mul(9, 10),
    (SprintLevel.divide, SprintOp.div) => div(9, 10),
    (SprintLevel.mixed, SprintOp.add) => add(100),
    (SprintLevel.mixed, SprintOp.sub) => sub(100),
    (SprintLevel.mixed, SprintOp.mul) => mul(12, 12),
    (SprintLevel.mixed, SprintOp.div) => div(12, 12),
    _ => false,
  };
}

void main() {
  test('seviye doğru sayısıyla artar: her 5 doğruda bir üst, 20 doğrudan sonra karışık', () {
    expect(SprintLevel.forCorrect(0), SprintLevel.addSmall);
    expect(SprintLevel.forCorrect(4), SprintLevel.addSmall);
    expect(SprintLevel.forCorrect(5), SprintLevel.addLarge);
    expect(SprintLevel.forCorrect(10), SprintLevel.times);
    expect(SprintLevel.forCorrect(15), SprintLevel.divide);
    expect(SprintLevel.forCorrect(20), SprintLevel.mixed);
    expect(SprintLevel.forCorrect(500), SprintLevel.mixed);
    expect(SprintLevel.forCorrect(-3), SprintLevel.addSmall);
    expect([for (final l in SprintLevel.values) l.from], [0, 5, 10, 15, 20]);
  });

  test('1000 tohumda her seviye: işlem doğru, sınırlar içinde, negatif yok, bölme tam, 4 benzersiz seçenek', () {
    for (var seed = 0; seed < 1000; seed++) {
      final gen = SprintQuestionGenerator(math.Random(seed));
      for (final level in SprintLevel.values) {
        SprintQuestion? previous;
        for (var i = 0; i < 6; i++) {
          final q = gen.next(level, previous: previous);
          final where = 'tohum $seed, $level: $q';
          expect(q.level, level, reason: where);
          expect(q.answer, _solve(q), reason: where);
          expect(q.answer, greaterThanOrEqualTo(0), reason: where);
          if (q.op == SprintOp.div) expect(q.a % q.b, 0, reason: where);
          expect(_inRange(q), isTrue, reason: where);
          expect(q.options, hasLength(SprintQuestionGenerator.optionCount), reason: where);
          expect(q.options.toSet(), hasLength(SprintQuestionGenerator.optionCount), reason: where);
          expect(q.options, contains(q.answer), reason: where);
          expect(q.options.every((o) => o >= 0), isTrue, reason: where);
          // Çeldiriciler yakın: en çok ±10 (onluk kayması) ya da çarpımda komşu tablo değeri kadar uzak.
          final reach = math.max(10, math.max(q.a, q.b)) + 3;
          expect(
            q.options.every((o) => (o - q.answer).abs() <= (q.op == SprintOp.mul ? reach : 10)),
            isTrue,
            reason: where,
          );
          expect(q.sameAs(previous), isFalse, reason: where);
          previous = q;
        }
      }
    }
  });

  test('seviyelerin işlemleri: 1-2 toplama/çıkarma, 3 çarpma, 4 bölme, 5 dördü karışık', () {
    final gen = SprintQuestionGenerator(math.Random(7));
    Set<SprintOp> opsOf(SprintLevel level) => {for (var i = 0; i < 400; i++) gen.next(level).op};
    expect(opsOf(SprintLevel.addSmall), {SprintOp.add, SprintOp.sub});
    expect(opsOf(SprintLevel.addLarge), {SprintOp.add, SprintOp.sub});
    expect(opsOf(SprintLevel.times), {SprintOp.mul});
    expect(opsOf(SprintLevel.divide), {SprintOp.div});
    expect(opsOf(SprintLevel.mixed), SprintOp.values.toSet());
  });

  test('doğru cevabın yeri karışık: 4 köşenin hepsine düşer', () {
    final gen = SprintQuestionGenerator(math.Random(3));
    final slots = <int>{};
    for (var i = 0; i < 200; i++) {
      final q = gen.next(SprintLevel.times);
      slots.add(q.options.indexOf(q.answer));
    }
    expect(slots, {0, 1, 2, 3});
  });
}
