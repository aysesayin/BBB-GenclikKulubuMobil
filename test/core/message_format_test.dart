import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:bbb_genclik_kulubu_app/l10n/message_format.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Çeviri tablosu ve metin doldurma (tool/codegen.dart üretir, lib/l10n/message_format.dart çizer).
void main() {
  String f(String m, Map<String, Object> a, [String locale = 'tr']) => formatMessage(m, a.keys.toList(), a.values.toList(), locale);

  test('değer yerine konur; değerin içindeki ayraç yeniden yorumlanmaz', () {
    expect(f('Aylık {price}', {'price': '{x} ₺'}), 'Aylık {x} ₺');
    expect(f('{a}{b}', {'a': 1, 'b': 'iki'}), '1iki');
    expect(f('düz metin', {'a': 1}), 'düz metin');
  });

  test('çoğul: sayıya özel durum, dilin kuralı, iç içe değer', () {
    const m = '{n, plural, =0{yok} other{{n} grup}} kaldı';
    expect([for (final n in [0, 1, 5]) f(m, {'n': n})], ['yok kaldı', '1 grup kaldı', '5 grup kaldı']);
    const ru = '{n, plural, =0{нет} one{{n} группа} few{{n} группы} many{{n} групп} other{{n} группы}}';
    expect([for (final n in [0, 1, 2, 5, 21]) f(ru, {'n': n}, 'ru')], ['нет', '1 группа', '2 группы', '5 групп', '21 группа']);
  });

  test('seçim: bilinmeyen değer other; iki ifade ve aradaki metin', () {
    const m = '{unit, select, day{gün} week{hafta} other{{unit}}} · {n, plural, =1{tek} other{{n}}}';
    expect(f(m, {'unit': 'week', 'n': 1}), 'hafta · tek');
    expect(f(m, {'unit': 'ay', 'n': 3}), 'ay · 3');
  });

  test('her dilde metin sırası kaymaz: düz ve değerli metinler kendi anahtarında', () {
    final l = {for (final c in LocaleController.supported) c: lookupAppLocalizations(Locale(c))};
    expect(l['tr']!.trnMonthlyFee, 'Aylık aidat');
    expect(l['tr']!.trnGroupCount(0), 'Grup yok');
    expect(l['ru']!.trnGroupCount(5), '5 групп');
    expect(l['en']!.trnMonthlyFee, 'Monthly fee');
    for (final e in l.entries) {
      expect(e.value.trnMonthly('750 ₺'), contains('750 ₺'), reason: e.key);
      expect(e.value.localeName, e.key);
    }
  });
}
