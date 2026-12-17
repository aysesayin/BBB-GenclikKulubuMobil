import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Dört işlem.
enum SprintOp {
  add('+'),
  sub('−'),
  mul('×'),
  div('÷');

  const SprintOp(this.symbol);

  /// Ekranda yazılan işaret (dile bağlı değil).
  final String symbol;
}

/// Zorluk basamakları: doğru sayısı arttıkça bir üste çıkılır.
enum SprintLevel {
  /// Toplama / çıkarma, 20'ye kadar.
  addSmall(1),

  /// Toplama / çıkarma, 100'e kadar.
  addLarge(2),

  /// Çarpım tablosu.
  times(3),

  /// Tam bölme.
  divide(4),

  /// Dört işlem karışık.
  mixed(5);

  const SprintLevel(this.number);

  final int number;

  /// Bu basamağa geçmek için gereken doğru sayısı.
  int get from => (number - 1) * perLevel;

  /// Her basamakta bu kadar doğrudan sonra bir üste geçilir.
  static const perLevel = 5;

  static SprintLevel forCorrect(int correct) => values[math.min(math.max(correct, 0) ~/ perLevel, values.length - 1)];
}

/// Tek soru: `a op b = answer`; [options] dört benzersiz, negatif olmayan seçenek (doğru cevap içinde).
@immutable
class SprintQuestion {
  const SprintQuestion({
    required this.a,
    required this.op,
    required this.b,
    required this.answer,
    required this.options,
    required this.level,
  });

  final int a, b, answer;
  final SprintOp op;
  final List<int> options;
  final SprintLevel level;

  bool sameAs(SprintQuestion? other) => other != null && other.a == a && other.b == b && other.op == op;

  @override
  String toString() => '$a ${op.symbol} $b = $answer $options';
}

/// Soru üretici. Çıkarmanın sonucu negatif olmaz, bölme tam çıkar; çeldiriciler doğru cevaba yakın, benzersiz ve
/// negatif değildir. Aynı soru art arda gelmez.
class SprintQuestionGenerator {
  SprintQuestionGenerator([math.Random? random]) : _r = random ?? math.Random();

  final math.Random _r;

  /// Seçenek sayısı (2×2 düğme).
  static const optionCount = 4;

  /// [lo, hi] aralığında (ikisi de dahil) rastgele tam sayı.
  int _between(int lo, int hi) => lo + _r.nextInt(hi - lo + 1);

  SprintQuestion next(SprintLevel level, {SprintQuestion? previous}) {
    for (var i = 0; i < 20; i++) {
      final q = _make(level);
      if (!q.sameAs(previous)) return q;
    }
    return _make(level);
  }

  SprintQuestion _make(SprintLevel level) => switch (level) {
    SprintLevel.addSmall => _r.nextBool() ? _add(level, 20) : _sub(level, 20),
    SprintLevel.addLarge => _r.nextBool() ? _add(level, 100) : _sub(level, 100),
    SprintLevel.times => _mul(level, 9, 10),
    SprintLevel.divide => _div(level, 9, 10),
    SprintLevel.mixed => switch (_r.nextInt(4)) {
      0 => _add(level, 100),
      1 => _sub(level, 100),
      2 => _mul(level, 12, 12),
      _ => _div(level, 12, 12),
    },
  };

  /// Toplam en çok [max]; iki terim de en az 1 (100'lükte en az 3, işlem tek basamağa düşmesin).
  SprintQuestion _add(SprintLevel level, int max) {
    final low = max > 20 ? 3 : 1;
    final a = _between(low, max - low);
    final b = _between(low, max - a);
    return _build(level, a, SprintOp.add, b, a + b);
  }

  /// Eksilen en çok [max]; sonuç en az 1 (negatif ya da sıfır çıkmaz).
  SprintQuestion _sub(SprintLevel level, int max) {
    final a = _between(max > 20 ? 12 : 3, max);
    final b = _between(max > 20 ? 3 : 1, a - 1);
    return _build(level, a, SprintOp.sub, b, a - b);
  }

  /// Çarpım tablosu: 2..[maxA] × 2..[maxB].
  SprintQuestion _mul(SprintLevel level, int maxA, int maxB) {
    final a = _between(2, maxA);
    final b = _between(2, maxB);
    return _r.nextBool() ? _build(level, a, SprintOp.mul, b, a * b) : _build(level, b, SprintOp.mul, a, a * b);
  }

  /// Tam bölme: bölen 2..[maxDivisor], bölüm 2..[maxQuotient].
  SprintQuestion _div(SprintLevel level, int maxDivisor, int maxQuotient) {
    final b = _between(2, maxDivisor);
    final q = _between(2, maxQuotient);
    return _build(level, b * q, SprintOp.div, b, q);
  }

  SprintQuestion _build(SprintLevel level, int a, SprintOp op, int b, int answer) =>
      SprintQuestion(a: a, op: op, b: b, answer: answer, options: _options(a, op, b, answer), level: level);

  /// Doğru cevap + üç yakın çeldirici, karışık sırada.
  List<int> _options(int a, SprintOp op, int b, int answer) {
    final near = <int>[
      ...switch (op) {
        // Toplama / çıkarmada sık yapılan hatalar: ±1, ±2, ±10 (onluk kayması).
        SprintOp.add || SprintOp.sub => [
          answer + 1,
          answer - 1,
          answer + 2,
          answer - 2,
          if (answer >= 10) ...[answer + 10, answer - 10],
        ],
        // Çarpımda komşu tablo değerleri: (a±1)·b, a·(b±1).
        SprintOp.mul => [answer + a, answer - a, answer + b, answer - b, answer + 1, answer - 1],
        SprintOp.div => [answer + 1, answer - 1, answer + 2, answer - 2, answer + 3],
      },
    ]..shuffle(_r);
    final picked = <int>{answer};
    for (final n in near) {
      if (picked.length == optionCount) break;
      if (n >= 0) picked.add(n);
    }
    // Yakınlar yetmezse (küçük cevapta negatifler elendi) yukarı doğru tamamla.
    for (var k = 1; picked.length < optionCount; k++) {
      picked.add(answer + k);
    }
    return picked.toList()..shuffle(_r);
  }
}
