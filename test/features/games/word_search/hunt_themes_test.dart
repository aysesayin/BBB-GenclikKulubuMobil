import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_generator.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_themes.dart';
import 'package:flutter_test/flutter_test.dart';

String _rev(String w) => w.split('').reversed.join();

void main() {
  test('en az 24 tema; her temada iki dilde en az 24 kelime, 3–8 harf, yalnız ızgara harfleri, tekrar ve iç içe kelime yok', () {
    expect(HuntTheme.values.length, greaterThanOrEqualTo(24));
    for (final lang in ['tr', 'en']) {
      final alphabet = HuntThemes.alphabetOf(lang).toSet();
      for (final t in HuntTheme.values) {
        final words = HuntThemes.wordsOf(t, lang);
        final why = '$lang/${t.name}';
        expect(words.length, greaterThanOrEqualTo(24), reason: why);
        expect(words.length, greaterThanOrEqualTo(3 * HuntGenerator.wordCount), reason: '$why: dilimler için az');
        expect(words.toSet(), hasLength(words.length), reason: '$why: tekrar');
        for (final w in words) {
          expect(w.length, inInclusiveRange(3, HuntGenerator.size), reason: '$why: $w');
          expect(w.split('').every(alphabet.contains), isTrue, reason: '$why: $w ızgara harfi değil');
          expect(_rev(w), isNot(w), reason: '$why: $w tersten de aynı');
          for (final o in words) {
            if (o == w) continue;
            expect(o.contains(w) || o.contains(_rev(w)), isFalse, reason: '$why: $w, $o içinde');
          }
        }
      }
    }
  });

  test('eski 10 tema başta ve aynı sırada (18 Aralık öncesi günlerin döngüsü bunlara bağlı)', () {
    expect(HuntThemes.legacyThemeCount, 10);
    expect(HuntThemes.legacyWordCount, 14);
    expect([for (final t in HuntTheme.values.take(HuntThemes.legacyThemeCount)) t.name], [
      'sport', 'music', 'science', 'tech', 'nature', 'bursa', 'kitchen', 'screen', 'career', 'travel', //
    ]);
    // Eski havuzun ilk ve son kelimesi yerinde (tam sırayı hunt_generator_test'teki eski günlerin izi denetler).
    expect(HuntThemes.wordsOf(HuntTheme.sport, 'tr').take(HuntThemes.legacyWordCount), [
      'FUTBOL', 'VOLEYBOL', 'TENİS', 'YÜZME', 'KOŞU', 'BOKS', 'GÜREŞ', 'HENTBOL', 'OKÇULUK', 'ESKRİM', 'KALECİ', //
      'HAKEM', 'MADALYA', 'ŞAMPİYON',
    ]);
    expect(HuntThemes.wordsOf(HuntTheme.travel, 'en')[HuntThemes.legacyWordCount - 1], 'GUIDE');
  });

  test('Türkçe kelimeler büyük harfe doğru döner (i → İ, ı → I)', () {
    final bursa = HuntThemes.wordsOf(HuntTheme.bursa, 'tr');
    expect(bursa, containsAll(['ULUDAĞ', 'KOZA', 'İSKENDER', 'İNEGÖL', 'NİLÜFER', 'KAPLICA']));
    expect(HuntThemes.wordsOf(HuntTheme.science, 'tr'), contains('MIKNATIS'));
    expect(HuntThemes.wordsOf(HuntTheme.weather, 'tr'), containsAll(['İLKBAHAR', 'ILIK', 'YILDIRIM']));
    expect(HuntThemes.alphabetTr, hasLength(29));
    expect(HuntThemes.alphabetEn, hasLength(26));
    expect(HuntThemes.languageOf('de'), 'tr');
    expect(HuntThemes.languageOf('en'), 'en');
  });
}
