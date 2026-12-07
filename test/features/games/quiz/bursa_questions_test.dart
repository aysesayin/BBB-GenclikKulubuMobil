import 'package:bbb_genclik_kulubu_app/features/games/quiz/data/bursa_questions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('banka: 25 soru, tekil kimlik', () {
    expect(bursaQuestions, hasLength(25));
    expect(bursaQuestions.map((q) => q.id).toSet(), hasLength(25));
    expect(bursaQuestions.map((q) => q.textTr).toSet(), hasLength(25));
  });

  for (final q in bursaQuestions) {
    test('soru ${q.id}: 4 tekil şık, geçerli doğru indeks, tr/en dolu', () {
      expect(q.optionsTr, hasLength(4));
      expect(q.optionsEn, hasLength(4));
      expect(q.optionsTr.toSet(), hasLength(4));
      expect(q.optionsEn.toSet(), hasLength(4));
      expect(q.correct, inInclusiveRange(0, 3));
      for (final s in [q.textTr, q.textEn, q.infoTr, q.infoEn, ...q.optionsTr, ...q.optionsEn]) {
        expect(s.trim(), isNotEmpty);
      }
    });
  }

  test('doğru şıklar tek bir yere yığılmaz', () {
    final counts = List.filled(4, 0);
    for (final q in bursaQuestions) {
      counts[q.correct]++;
    }
    expect(counts.every((c) => c > 0), isTrue);
  });
}
