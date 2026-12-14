import 'package:bbb_genclik_kulubu_app/features/buan/tasks/photo_report/widgets/utf16_length_limiter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TextEditingValue value(String text, [int? cursor]) =>
      TextEditingValue(text: text, selection: TextSelection.collapsed(offset: cursor ?? text.length));

  TextEditingValue format(int max, String newText, {String old = '', int? cursor}) =>
      Utf16LengthLimiter(max).formatEditUpdate(value(old), value(newText, cursor));

  test('sınır UTF-16 birimiyle: emoji 2 birim sayılır (sunucu .NET string.Length ile aynı)', () {
    // 9 harf + 1 emoji = 11 birim; 10 birimlik sınırda emoji sığmaz, yarım da kalmaz.
    final r = format(10, 'Parktaki 😀', old: 'Parktaki ');
    expect(r.text, 'Parktaki ');
    expect(r.text.length, 9);
    expect(r.selection, const TextSelection.collapsed(offset: 9));

    expect(format(11, 'Parktaki 😀').text, 'Parktaki 😀', reason: 'tam sınırda kalır');
  });

  test('sınır içi metin değişmez (aynı nesne)', () {
    final v = value('kısa');
    expect(const Utf16LengthLimiter(10).formatEditUpdate(value(''), v), same(v));
  });

  test('truncate sondan kısaltır; grafem kümesi (bayrak, ten rengi, birleşik harf) bölünmez', () {
    expect(Utf16LengthLimiter.truncate('ab🇹🇷cd', 4), 'ab', reason: 'bayrak 4 birim, yarısı alınmaz');
    expect(Utf16LengthLimiter.truncate('ab🇹🇷cd', 6), 'ab🇹🇷');
    expect(Utf16LengthLimiter.truncate('👍🏽x', 3), '', reason: 'ten rengiyle 4 birim');
    expect(Utf16LengthLimiter.truncate('éé', 3), 'é', reason: 'birleşik vurgu harfinden ayrılmaz');
    expect(Utf16LengthLimiter.truncate('abc', 5), 'abc');
  });

  test('imleç ve seçim kısaltılmış metnin dışına taşmaz', () {
    final r = const Utf16LengthLimiter(5).formatEditUpdate(
      value('abc'),
      const TextEditingValue(text: 'abcdefgh', selection: TextSelection(baseOffset: 2, extentOffset: 8)),
    );
    expect(r.text, 'abcde');
    expect(r.selection, const TextSelection(baseOffset: 2, extentOffset: 5));
  });

  test('metin sınırdayken imleç tek noktadaysa yeni girdi reddedilir: ortaya yazma ve yapıştırma sondan silmez', () {
    const limiter = Utf16LengthLimiter(5);
    final old = value('abcde', 2);
    expect(limiter.formatEditUpdate(old, value('abXcde', 3)), same(old), reason: 'ortaya yazılan harf "e"yi silmez');
    expect(limiter.formatEditUpdate(old, value('abXYZcde', 5)), same(old), reason: 'ortaya yapıştırma');
    final end = value('abcde');
    expect(limiter.formatEditUpdate(end, value('abcde😀')), same(end), reason: 'sona emoji');
  });

  test('sınırın altındaki metne ortaya yapıştırma: yalnız girilen metin sığdığı kadar alınır, imlecin ardı korunur', () {
    const limiter = Utf16LengthLimiter(5);
    final r = limiter.formatEditUpdate(value('abc', 1), value('aWXYZbc', 5));
    expect(r.text, 'aWXbc');
    expect(r.selection, const TextSelection.collapsed(offset: 3));

    // 4 birimlik metne ortadan 2 birimlik emoji: sığmaz, yarım da alınmaz; eski değer kalır.
    final four = value('abcd', 2);
    expect(limiter.formatEditUpdate(four, value('ab😀cd', 4)), same(four));
    // Yapıştırılan metinde emoji sınırda bölünmez (2 birimlik yerde "1" ve emojinin yarısı değil, yalnız "1").
    expect(const Utf16LengthLimiter(4).formatEditUpdate(value('ab', 1), value('a1😀2b', 5)).text, 'a1b');
  });

  test('sınırdaki metinde seçili parçanın yerine yapıştırma: seçimin boşalttığı kadar alınır', () {
    const limiter = Utf16LengthLimiter(5);
    final r = limiter.formatEditUpdate(
      const TextEditingValue(text: 'abcde', selection: TextSelection(baseOffset: 1, extentOffset: 3)),
      value('aXYZde', 4),
    );
    expect(r.text, 'aXYde');
    expect(r.selection, const TextSelection.collapsed(offset: 3));
  });

  test('IME composing aralığı korunur: girilen parça kısalınca ve sondan kısaltmada kırpılır', () {
    const limiter = Utf16LengthLimiter(5);
    // Yazılan sözcük (composing) imleçte; sığmayan kısmı atılır, aralık kalan kısma kırpılır.
    final typed = limiter.formatEditUpdate(
      const TextEditingValue(text: 'abc', selection: TextSelection.collapsed(offset: 3), composing: TextRange(start: 2, end: 3)),
      const TextEditingValue(text: 'abcdef', selection: TextSelection.collapsed(offset: 6), composing: TextRange(start: 2, end: 6)),
    );
    expect(typed.text, 'abcde');
    expect(typed.selection, const TextSelection.collapsed(offset: 5));
    expect(typed.composing, const TextRange(start: 2, end: 5));

    // Biçime uymayan değişiklik (IME önerisi sözcüğü değiştirdi): sondan kısaltılır, composing kırpılır.
    final replaced = const Utf16LengthLimiter(6).formatEditUpdate(
      const TextEditingValue(text: 'a teh', selection: TextSelection.collapsed(offset: 5), composing: TextRange(start: 2, end: 5)),
      const TextEditingValue(text: 'a thee ', selection: TextSelection.collapsed(offset: 7), composing: TextRange(start: 2, end: 7)),
    );
    expect(replaced.text, 'a thee');
    expect(replaced.selection, const TextSelection.collapsed(offset: 6));
    expect(replaced.composing, const TextRange(start: 2, end: 6));

    // Composing aralığı kısaltılan kısımda kalırsa kalkar.
    final dropped = limiter.formatEditUpdate(
      const TextEditingValue(text: 'abc', selection: TextSelection.collapsed(offset: 1)),
      const TextEditingValue(text: 'abcdef gh', selection: TextSelection.collapsed(offset: 9), composing: TextRange(start: 7, end: 9)),
    );
    expect(dropped.text, 'abcde');
    expect(dropped.composing, TextRange.empty);
  });
}
