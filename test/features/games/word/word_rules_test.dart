import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_list.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _h = LetterState.hit, _p = LetterState.present, _a = LetterState.absent;

void main() {
  group('kelime havuzu', () {
    test('en az 60 kelime, hepsi 5 Türkçe harf, tekrarsız', () {
      const words = DailyWordList.answers;
      expect(words.length, greaterThanOrEqualTo(60));
      for (final w in words) {
        expect(w.runes.length, WordRules.length, reason: w);
        expect(w.split('').length, WordRules.length, reason: w);
        expect(w.split('').every(isTurkishLetter), isTrue, reason: w);
        expect(trUpper(w), w, reason: '$w Türkçe büyük harfle yazılmalı');
      }
      expect(words.toSet().length, words.length);
    });

    test('alfabe 29 harf', () {
      expect(WordRules.alphabet.length, 29);
      for (final ch in ['Q', 'W', 'X', 'i', 'ı', '1', 'AB', '']) {
        expect(isTurkishLetter(ch), isFalse, reason: ch);
      }
      for (final ch in ['İ', 'I', 'Ş', 'Ğ', 'Ç', 'Ö', 'Ü']) {
        expect(isTurkishLetter(ch), isTrue, reason: ch);
      }
    });
  });

  group('Türkçe büyük harf', () {
    test('i → İ, ı → I, diğerleri', () {
      expect(trUpper('i'), 'İ');
      expect(trUpper('ı'), 'I');
      expect(trUpper('şçğöü'), 'ŞÇĞÖÜ');
      expect(trUpper('hisar'), 'HİSAR');
      expect(trUpper('çınar'), 'ÇINAR');
      expect(trUpper('İ'), 'İ');
    });
  });

  group('değerlendirme', () {
    test('tam isabet', () => expect(evaluateGuess('KUBBE', 'KUBBE'), [_h, _h, _h, _h, _h]));

    test('hepsi yanlış yerde', () => expect(evaluateGuess('SABUR', 'BURSA'), [_p, _p, _p, _p, _p]));

    test('hiçbiri yok', () => expect(evaluateGuess('ÇİĞDE', 'KUBAR'), [_a, _a, _a, _a, _a]));

    test('tekrarlı harf: cevaptaki adet kadar renklenir', () {
      // KUBBE / BEBEK: ortadaki B isabet; kalan B, E, K var; ikinci E fazladan → yok.
      expect(evaluateGuess('BEBEK', 'KUBBE'), [_p, _p, _h, _a, _p]);
      // HAMAM / AAAAA: iki A isabet, fazlası yok.
      expect(evaluateGuess('AAAAA', 'HAMAM'), [_a, _h, _a, _h, _a]);
      // KAYAK / AAKKA: 2. A isabet; kalan bir A ve iki K var → son A fazladan.
      expect(evaluateGuess('AAKKA', 'KAYAK'), [_p, _h, _p, _p, _a]);
    });

    test('isabet "var"dan önce harcanır', () {
      // ŞEKER / EEEEE: yalnız 2. ve 4. E isabet; diğerleri yok (var değil).
      expect(evaluateGuess('EEEEE', 'ŞEKER'), [_a, _h, _a, _h, _a]);
    });

    test('İ ile I ayrı harf', () {
      expect(evaluateGuess('HISAR', 'HİSAR'), [_h, _a, _h, _h, _h]);
    });
  });

  group('günün kelimesi', () {
    const list = ['AAAAA', 'BBBBB', 'CCCCC'];

    test('başlangıç günü ilk kelime, sonra sırayla, döngü', () {
      expect(dailyAnswer(DateTime(2026), answers: list), 'AAAAA');
      expect(dailyAnswer(DateTime(2026, 1, 2), answers: list), 'BBBBB');
      expect(dailyAnswer(DateTime(2026, 1, 4), answers: list), 'AAAAA');
      expect(dailyAnswer(DateTime(2025, 12, 31), answers: list), 'CCCCC');
    });

    test('gün içinde saat değişmez', () {
      expect(dailyAnswer(DateTime(2026, 12, 7)), dailyAnswer(DateTime(2026, 12, 7, 23, 59, 59)));
      expect(dailyAnswer(DateTime(2026, 12, 7)), isNot(dailyAnswer(DateTime(2026, 12, 8))));
    });

    test('yaz saati geçişinde gün sayısı kaymaz', () {
      expect(dayNumberOf(DateTime(2026, 3, 29, 12)) - dayNumberOf(DateTime(2026, 3, 28, 12)), 1);
      expect(dayNumberOf(DateTime(2026, 10, 25, 12)) - dayNumberOf(DateTime(2026, 10, 24, 12)), 1);
    });

    test('gün anahtarı ve yeni kelime anı', () {
      expect(dayKeyOf(DateTime(2026, 12, 7, 15)), '2026-12-07');
      expect(nextWordAt(DateTime(2026, 12, 31, 15)), DateTime(2027));
    });
  });
}
