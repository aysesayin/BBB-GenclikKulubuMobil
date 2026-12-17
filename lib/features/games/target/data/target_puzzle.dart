import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Hedef Sayı'nın dört işlemi. Sembol ekranda ve paylaşımda aynı (gerçek eksi, çarpı ve bölü işaretleri).
enum TargetOp {
  add('+'),
  subtract('−'),
  multiply('×'),
  divide('÷');

  const TargetOp(this.symbol);

  final String symbol;

  /// `a op b`; kural dışıysa ([whyInvalid]) null. Sayılar her zaman pozitif tam sayıdır.
  int? apply(int a, int b) => whyInvalid(a, b) != null
      ? null
      : switch (this) {
          TargetOp.add => a + b,
          TargetOp.subtract => a - b,
          TargetOp.multiply => a * b,
          TargetOp.divide => a ~/ b,
        };

  /// İşlem neden yapılamaz; yapılabiliyorsa null. Her ara sonuç pozitif tam sayı olmalı.
  TargetRule? whyInvalid(int a, int b) => switch (this) {
    TargetOp.subtract when a == b => TargetRule.zero,
    TargetOp.subtract when a < b => TargetRule.negative,
    TargetOp.divide when b <= 0 || a % b != 0 => TargetRule.notWhole,
    _ => null,
  };
}

/// Kural dışı işlemin nedeni (ekranda kısa açıklama).
enum TargetRule {
  /// Küçükten büyük çıkarıldı.
  negative,

  /// Bir sayı kendisinden çıkarıldı.
  zero,

  /// Bölme tam çıkmıyor.
  notWhole,
}

/// Tek adım: `a op b = result` ("50 × 4 = 200").
@immutable
class TargetStep {
  const TargetStep(this.a, this.op, this.b, this.result);

  final int a;
  final TargetOp op;
  final int b;
  final int result;

  @override
  bool operator ==(Object other) =>
      other is TargetStep && other.a == a && other.op == op && other.b == b && other.result == result;

  @override
  int get hashCode => Object.hash(a, op, b, result);

  @override
  String toString() => '$a ${op.symbol} $b = $result';
}

/// Günün bulmacası: 6 sayı (4 küçük 1–10, tekrar olabilir; 2 büyük 25 / 50 / 75 / 100'den, farklı) ve 101–500 arası
/// hedef. Hedef sayılardan rastgele ama geçerli bir işlem dizisiyle KURULUR (her ara sonuç pozitif tam sayı, bölme yalnız
/// tam bölünürse): her gün çözülebilir, kurulan çözüm [solution]'da saklanır. Hedef sayılardan biri olamaz, tek işlemle de
/// bulunamaz (çok kolay gün elenir). Herkese aynı gün aynı bulmaca ([TargetPuzzle.ofDay]).
@immutable
class TargetPuzzle {
  const TargetPuzzle({required this.numbers, required this.target, required this.solution});

  /// Ekrandaki sıra: küçükten büyüğe.
  final List<int> numbers;
  final int target;

  /// Günün çözümü (yalnız hedefe katkısı olan adımlar, sırasıyla).
  final List<TargetStep> solution;

  static const smallCount = 4;
  static const largePool = [25, 50, 75, 100];
  static const largeCount = 2;
  static const minTarget = 101;
  static const maxTarget = 500;

  /// Çözümdeki ara sonuçların üst sınırı (günün çözümü okunaklı kalsın; oyuncu daha büyük sayılar da kurabilir).
  static const maxIntermediate = 1000;

  /// Günün bulmacası (gün tohumlu; herkese aynı).
  factory TargetPuzzle.ofDay(int dayNumber) => generate(math.Random(dayNumber * 7919 + 2027));

  /// [rnd]'den bulmaca kurar: önce günün yüzlüğü seçilir (101–200 … 401–500; hedefler aralığa eşit dağılsın), sayılar
  /// çekilir, hedef rastgele geçerli işlemlerle kurulur; uygun hedef çıkmazsa (yüzlük dışı, çok kolay) yeniden denenir.
  static TargetPuzzle generate(math.Random rnd) {
    final lo = minTarget + 100 * rnd.nextInt((maxTarget - minTarget + 1) ~/ 100);
    final hi = lo + 99;
    while (true) {
      final large = [...largePool]..shuffle(rnd);
      final numbers = [for (var i = 0; i < smallCount; i++) 1 + rnd.nextInt(10), ...large.take(largeCount)]..sort();
      final easy = oneStepValues(numbers);
      for (var attempt = 0; attempt < 80; attempt++) {
        final built = _build(numbers, rnd);
        if (built == null) continue;
        final (target, solution) = built;
        if (target < lo || target > hi || numbers.contains(target) || easy.contains(target)) continue;
        return TargetPuzzle(numbers: List.unmodifiable(numbers), target: target, solution: List.unmodifiable(solution));
      }
    }
  }

  /// Sayılardan tek işlemle bulunabilen bütün sonuçlar (iki sıra, dört işlem).
  static Set<int> oneStepValues(List<int> numbers) => {
    for (var i = 0; i < numbers.length; i++)
      for (var j = 0; j < numbers.length; j++)
        if (i != j)
          for (final op in TargetOp.values) ?op.apply(numbers[i], numbers[j]),
  };

  /// 2–5 adımlık rastgele yürüyüş; son adımın sonucu hedef adayıdır. Her adım çoğunlukla bir önceki sonucu kullanır;
  /// sonunda yalnız hedefe katkısı olan adımlar kalır (en az 2).
  static (int, List<TargetStep>)? _build(List<int> numbers, math.Random rnd) {
    final pool = [for (final n in numbers) (value: n, deps: const <int>{})];
    final steps = <TargetStep>[];
    final walk = 2 + rnd.nextInt(4);
    for (var k = 0; k < walk; k++) {
      final next = _randomStep(pool, rnd, useLast: k > 0 && rnd.nextDouble() < .75);
      if (next == null) return null;
      final (i, j, step) = next;
      final deps = {...pool[i].deps, ...pool[j].deps, steps.length};
      steps.add(step);
      // Önce büyük indeks silinir, küçüğün yeri kaymasın; sonuç en sona ("son sonuç").
      for (final x in [math.max(i, j), math.min(i, j)]) {
        pool.removeAt(x);
      }
      pool.add((value: step.result, deps: deps));
    }
    final last = pool.last;
    if (last.value < minTarget || last.value > maxTarget || last.deps.length < 2) return null;
    final used = last.deps.toList()..sort();
    return (last.value, [for (final s in used) steps[s]]);
  }

  /// Havuzdan iki sayı ve bir işlem: (i, j, adım). [useLast] → biri son sonuç. Hiçbiri uymazsa null.
  static (int, int, TargetStep)? _randomStep(
    List<({int value, Set<int> deps})> pool,
    math.Random rnd, {
    required bool useLast,
  }) {
    // Ağırlıklar: toplama ve çarpma sık, çıkarma orta, bölme seyrek (tam bölünen çift az).
    const weighted = [
      TargetOp.add,
      TargetOp.add,
      TargetOp.multiply,
      TargetOp.multiply,
      TargetOp.multiply,
      TargetOp.subtract,
      TargetOp.subtract,
      TargetOp.divide,
    ];
    for (var tries = 0; tries < 40; tries++) {
      final i = useLast ? pool.length - 1 : rnd.nextInt(pool.length);
      var j = rnd.nextInt(pool.length - 1);
      if (j >= i) j++;
      final x = pool[i].value;
      final y = pool[j].value;
      final op = weighted[rnd.nextInt(weighted.length)];
      // Büyük sayı önce: çıkarma ve bölme ancak böyle olur, toplama ve çarpma da çözümde düzgün okunur.
      final (a, b) = x < y ? (y, x) : (x, y);
      final r = op.apply(a, b);
      if (r == null || r > maxIntermediate) continue;
      // Hiçbir şey değiştirmeyen ya da boşa giden adım yok: ×1, ÷1, işlenenlerden birine eşit sonuç (10 − 5, 25 ÷ 5).
      if ((op == TargetOp.multiply || op == TargetOp.divide) && (a == 1 || b == 1)) continue;
      if (r == a || r == b) continue;
      return (i, j, TargetStep(a, op, b, r));
    }
    return null;
  }

  /// [steps] bu sayılarla geçerli mi: her adımın iki sayısı o an elde var, sonuç kurallara uygun ve doğru. Testler ve
  /// kayıt denetimi için.
  bool isValidSolution(List<TargetStep> steps) {
    final hand = [...numbers];
    for (final s in steps) {
      if (!hand.remove(s.a) || !hand.remove(s.b)) return false;
      if (s.op.apply(s.a, s.b) != s.result) return false;
      hand.add(s.result);
    }
    return steps.isNotEmpty && steps.last.result == target;
  }
}
