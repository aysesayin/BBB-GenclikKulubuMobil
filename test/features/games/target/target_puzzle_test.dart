import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart' show dayNumberOf;
import 'package:bbb_genclik_kulubu_app/features/games/target/data/target_puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kuraldan bağımsız hesap: a op b; pozitif tam sayı değilse null.
int? _calc(int a, TargetOp op, int b) => switch (op) {
  TargetOp.add => a + b,
  TargetOp.subtract => a - b > 0 ? a - b : null,
  TargetOp.multiply => a * b,
  TargetOp.divide => a % b == 0 ? a ~/ b : null,
};

void main() {
  group('TargetOp', () {
    test('dört işlem; eksi, sıfır ve tam çıkmayan bölme kural dışı', () {
      expect(TargetOp.add.apply(3, 4), 7);
      expect(TargetOp.subtract.apply(10, 4), 6);
      expect(TargetOp.multiply.apply(25, 4), 100);
      expect(TargetOp.divide.apply(100, 4), 25);

      expect(TargetOp.subtract.apply(4, 10), isNull);
      expect(TargetOp.subtract.whyInvalid(4, 10), TargetRule.negative);
      expect(TargetOp.subtract.apply(5, 5), isNull);
      expect(TargetOp.subtract.whyInvalid(5, 5), TargetRule.zero);
      expect(TargetOp.divide.apply(100, 3), isNull);
      expect(TargetOp.divide.whyInvalid(100, 3), TargetRule.notWhole);
      expect(TargetOp.divide.whyInvalid(3, 100), TargetRule.notWhole);
      expect(TargetOp.add.whyInvalid(1, 1), isNull);
      expect(TargetOp.multiply.whyInvalid(1, 1), isNull);
    });

    test('ekrandaki semboller', () {
      expect([for (final o in TargetOp.values) o.symbol], ['+', '−', '×', '÷']);
      expect(const TargetStep(50, TargetOp.multiply, 4, 200).toString(), '50 × 4 = 200');
    });
  });

  group('TargetPuzzle.ofDay', () {
    test('365 gün: 4 küçük + 2 farklı büyük sayı, hedef 101–500, saklanan çözüm geçerli, kolay gün yok', () {
      final start = dayNumberOf(DateTime(2026, 12, 17));
      for (var d = start; d < start + 365; d++) {
        final p = TargetPuzzle.ofDay(d);
        final reason = 'gün $d: ${p.numbers} → ${p.target} (${p.solution})';

        expect(p.numbers, hasLength(6), reason: reason);
        final small = p.numbers.where((n) => n <= 10).toList();
        final large = p.numbers.where((n) => n > 10).toList();
        expect(small, hasLength(4), reason: reason);
        expect(small.every((n) => n >= 1 && n <= 10), isTrue, reason: reason);
        expect(large, hasLength(2), reason: reason);
        expect(large.every(TargetPuzzle.largePool.contains), isTrue, reason: reason);
        expect(large.toSet(), hasLength(2), reason: reason);
        expect(p.numbers, [...p.numbers]..sort(), reason: reason);

        expect(p.target, inInclusiveRange(101, 500), reason: reason);
        expect(p.numbers, isNot(contains(p.target)), reason: reason);

        // Tek işlemle bulunamaz (her sıra, her işlem).
        for (var i = 0; i < 6; i++) {
          for (var j = 0; j < 6; j++) {
            if (i == j) continue;
            for (final op in TargetOp.values) {
              expect(_calc(p.numbers[i], op, p.numbers[j]), isNot(p.target), reason: '$reason: tek işlem');
            }
          }
        }

        // Çözüm elde olan sayılarla, kurallara uygun adım adım hedefe varır (en az 2 adım).
        expect(p.solution.length, greaterThanOrEqualTo(2), reason: reason);
        final hand = [...p.numbers];
        for (final s in p.solution) {
          expect(hand.remove(s.a), isTrue, reason: '$reason: ${s.a} elde yok');
          expect(hand.remove(s.b), isTrue, reason: '$reason: ${s.b} elde yok');
          expect(_calc(s.a, s.op, s.b), s.result, reason: '$reason: $s');
          expect(s.result, greaterThan(0), reason: reason);
          hand.add(s.result);
        }
        expect(p.solution.last.result, p.target, reason: reason);
        expect(p.isValidSolution(p.solution), isTrue, reason: reason);
      }
    });

    test('aynı gün aynı bulmaca, başka gün başka', () {
      final a = TargetPuzzle.ofDay(400);
      final b = TargetPuzzle.ofDay(400);
      expect(b.numbers, a.numbers);
      expect(b.target, a.target);
      expect(b.solution, a.solution);
      final days = [for (var d = 400; d < 410; d++) TargetPuzzle.ofDay(d)];
      expect({for (final p in days) '${p.numbers}-${p.target}'}.length, greaterThan(5));
    });

    test('isValidSolution: elde olmayan sayı, yanlış sonuç ya da hedefe varmayan çözüm geçersiz', () {
      const p = TargetPuzzle(
        numbers: [2, 3, 4, 5, 25, 100],
        target: 312,
        solution: [TargetStep(100, TargetOp.add, 4, 104), TargetStep(104, TargetOp.multiply, 3, 312)],
      );
      expect(p.isValidSolution(p.solution), isTrue);
      expect(p.isValidSolution(const [TargetStep(100, TargetOp.add, 7, 107)]), isFalse);
      expect(p.isValidSolution(const [TargetStep(100, TargetOp.add, 4, 105)]), isFalse);
      expect(p.isValidSolution(const [TargetStep(100, TargetOp.add, 4, 104)]), isFalse);
      expect(
        p.isValidSolution(const [TargetStep(100, TargetOp.add, 4, 104), TargetStep(100, TargetOp.add, 3, 103)]),
        isFalse,
      );
      expect(p.isValidSolution(const []), isFalse);
    });

    test('oneStepValues: tek işlemle çıkan sonuçlar', () {
      final v = TargetPuzzle.oneStepValues(const [2, 100]);
      expect(v, {102, 98, 200, 50});
    });
  });
}
