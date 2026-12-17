import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_generator.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_puzzle.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_themes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/widgets/hunt_drag.dart';
import 'package:flutter_test/flutter_test.dart';

String _rev(String w) => w.split('').reversed.join();

/// FNV-1a (32 bit): eski günlerin ızgaralarının izi.
int _fnv(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h;
}

void main() {
  group('themeOf', () {
    test('büyük havuz 18 Aralık 2026\'da başlar', () {
      expect(HuntGenerator.poolStart, dayNumberOf(DateTime(2026, 12, 18)));
    });

    test('ardışık iki gün aynı tema gelmez; her döngüde her tema bir kez', () {
      for (var d = -20; d < 2000; d++) {
        expect(HuntGenerator.themeOf(d), isNot(HuntGenerator.themeOf(d + 1)), reason: 'gün $d');
      }
      // 18 Aralık öncesi: ilk 10 tema, eski döngü.
      const old = HuntThemes.legacyThemeCount;
      for (var cycle = 0; (cycle + 1) * old <= HuntGenerator.poolStart; cycle++) {
        final themes = {for (var i = 0; i < old; i++) HuntGenerator.themeOf(cycle * old + i)};
        expect(themes, hasLength(old), reason: 'eski döngü $cycle');
        expect(themes.every((t) => t.index < old), isTrue, reason: 'eski döngü $cycle');
      }
      final n = HuntTheme.values.length;
      for (var cycle = 0; cycle < 50; cycle++) {
        final themes = {for (var i = 0; i < n; i++) HuntGenerator.themeOf(HuntGenerator.poolStart + cycle * n + i)};
        expect(themes, hasLength(n), reason: 'döngü $cycle');
      }
    });
  });

  group('forDay', () {
    final start = dayNumberOf(DateTime(2026, 12, 17));
    const days = 3 * 365;
    late final puzzles = {
      for (final lang in ['tr', 'en']) lang: [for (var d = start; d < start + days; d++) HuntGenerator.forDay(d, lang)],
    };

    test('3 yıl (3 × 365 gün) × 2 dil: 7 kelime temadan, iç içe değil, yerleşim geçerli, her kelime ızgarada tam bir kez', () {
      for (final lang in ['tr', 'en']) {
        for (var i = 0; i < days; i++) {
          final d = start + i;
          final p = puzzles[lang]![i];
          final why = 'gün $d ($lang)';
          expect(p.language, lang);
          expect(p.theme, HuntGenerator.themeOf(d), reason: why);
          expect(p.size, HuntGenerator.size);
          expect(p.letters, hasLength(p.size * p.size), reason: why);
          final alphabet = HuntThemes.alphabetOf(lang).toSet();
          expect(p.letters.every(alphabet.contains), isTrue, reason: '$why: harf dışı');
          final themeWords = HuntThemes.wordsOf(p.theme, lang);
          final words = [for (final x in p.placements) x.word];
          expect(words, hasLength(HuntGenerator.wordCount), reason: why);
          expect(words.toSet(), hasLength(words.length), reason: why);
          expect(themeWords, containsAll(words), reason: why);
          for (final w in words) {
            expect(_rev(w), isNot(w), reason: '$why: $w tersten de aynı');
            for (final o in words) {
              if (o == w) continue;
              expect(o.contains(w) || o.contains(_rev(w)), isFalse, reason: '$why: $w, $o içinde');
            }
          }
          final lines = <HuntDir, Set<HuntCell>>{};
          for (final x in p.placements) {
            expect(p.contains(x.start) && p.contains(x.end), isTrue, reason: '$why: ${x.word} dışarı taşıyor');
            expect([for (final c in x.cells) p.letterAt(c)].join(), x.word, reason: '$why: ${x.word}');
            expect(HuntPuzzle.occurrences(p.letters, p.size, x.word), 1, reason: '$why: ${x.word} tam bir kez değil');
            final same = lines.putIfAbsent(x.dir, () => {});
            expect(x.cells.any(same.contains), isFalse, reason: '$why: ${x.word} aynı doğrultuda üst üste');
            same.addAll(x.cells);
          }
          expect(lines.length, greaterThanOrEqualTo(HuntGenerator.minDirections), reason: '$why: yönler karışık değil');
        }
      }
    });

    test('tema geri geldiğinde kelimeler bir önceki gelişinden tamamen farklı; aynı yedili 3 yılda hiç tekrar etmez', () {
      for (final lang in ['tr', 'en']) {
        final last = <HuntTheme, Set<String>>{};
        final seen = <String, int>{};
        for (var i = 0; i < days; i++) {
          final d = start + i;
          if (d < HuntGenerator.poolStart) continue;
          final p = puzzles[lang]![i];
          final words = {for (final x in p.placements) x.word};
          final before = last[p.theme];
          if (before != null) {
            expect(words.intersection(before), isEmpty, reason: 'gün $d ($lang, ${p.theme.name}): önceki gelişle ortak');
          }
          last[p.theme] = words;
          final key = (words.toList()..sort()).join('|');
          expect(seen[key], isNull, reason: 'gün $d ($lang): ${seen[key]}. günün kelimeleri tekrar');
          seen[key] = d;
        }
      }
    });

    test('18 Aralık 2026 öncesi günler eskisiyle birebir aynı (kayıtlı ilerleme bozulmaz)', () {
      final buf = StringBuffer();
      for (var d = dayNumberOf(DateTime(2026, 11, 1)); d <= dayNumberOf(DateTime(2026, 12, 17)); d++) {
        for (final lang in ['tr', 'en']) {
          final p = HuntGenerator.forDay(d, lang);
          expect(p.theme.index, lessThan(HuntThemes.legacyThemeCount), reason: 'gün $d');
          expect(
            HuntThemes.wordsOf(p.theme, lang).take(HuntThemes.legacyWordCount),
            containsAll([for (final x in p.placements) x.word]),
            reason: 'gün $d ($lang)',
          );
          buf.write('$d|$lang|${p.theme.name}|${p.letters.join()}|');
          for (final x in p.placements) {
            buf.write('${x.word}@${x.start.row},${x.start.col},${x.dir.name};');
          }
          buf.write('\n');
        }
      }
      expect(_fnv(buf.toString()).toRadixString(16), '8f5ebabd');
    });

    test('aynı gün aynı bulmaca; dil kelimeyi değiştirir, temayı değil; ertesi gün başka', () {
      for (final day in [start, HuntGenerator.poolStart + 40]) {
        final a = HuntGenerator.forDay(day, 'tr');
        final b = HuntGenerator.forDay(day, 'tr');
        expect(b.letters, a.letters);
        expect([for (final x in b.placements) x.word], [for (final x in a.placements) x.word]);
        final en = HuntGenerator.forDay(day, 'en');
        expect(en.theme, a.theme);
        expect(en.letters, isNot(a.letters));
        expect(HuntGenerator.forDay(day + 1, 'tr').letters, isNot(a.letters));
      }
    });
  });

  group('HuntPuzzle', () {
    test('düz çizgi, çizginin hücreleri, iki uçtan eşleşme', () {
      expect(HuntPuzzle.isLine(const HuntCell(0, 0), const HuntCell(0, 4)), isTrue);
      expect(HuntPuzzle.isLine(const HuntCell(0, 0), const HuntCell(3, 3)), isTrue);
      expect(HuntPuzzle.isLine(const HuntCell(5, 1), const HuntCell(2, 4)), isTrue);
      expect(HuntPuzzle.isLine(const HuntCell(0, 0), const HuntCell(1, 2)), isFalse);
      expect(HuntPuzzle.isLine(const HuntCell(2, 2), const HuntCell(2, 2)), isFalse);
      expect(HuntPuzzle.lineCells(const HuntCell(3, 0), const HuntCell(1, 2)), const [
        HuntCell(3, 0),
        HuntCell(2, 1),
        HuntCell(1, 2),
      ]);
      const p = HuntPlacement(word: 'KOZA', start: HuntCell(4, 1), dir: HuntDir.upRight);
      expect(p.end, const HuntCell(1, 4));
      expect(p.matches(const HuntCell(4, 1), const HuntCell(1, 4)), isTrue);
      expect(p.matches(const HuntCell(1, 4), const HuntCell(4, 1)), isTrue);
      expect(p.matches(const HuntCell(4, 1), const HuntCell(2, 3)), isFalse);
    });

    test('sayım sekiz yönde (tersten okunuş da)', () {
      final letters = List.filled(16, 'X');
      letters.setRange(0, 3, ['A', 'B', 'C']);
      expect(HuntPuzzle.occurrences(letters, 4, 'ABC'), 1);
      expect(HuntPuzzle.occurrences(letters, 4, 'CBA'), 1);
      letters.setRange(12, 15, ['C', 'B', 'A']);
      expect(HuntPuzzle.occurrences(letters, 4, 'ABC'), 2);
    });
  });

  group('huntSnapEnd', () {
    const cell = 40.0;
    Offset at(double row, double col) => Offset((col + .5) * cell, (row + .5) * cell);

    test('en yakın yöne oturur, ızgarada kalır', () {
      const s = HuntCell(3, 3);
      expect(huntSnapEnd(s, at(3.2, 3.1), cell, 8), s);
      expect(huntSnapEnd(s, at(3, 6), cell, 8), const HuntCell(3, 6));
      expect(huntSnapEnd(s, at(3.4, 6), cell, 8), const HuntCell(3, 6));
      expect(huntSnapEnd(s, at(6, 3), cell, 8), const HuntCell(6, 3));
      expect(huntSnapEnd(s, at(5.8, 6.2), cell, 8), const HuntCell(6, 6));
      expect(huntSnapEnd(s, at(1, 5), cell, 8), const HuntCell(1, 5));
      expect(huntSnapEnd(s, at(3, 0), cell, 8), const HuntCell(3, 0));
      expect(huntSnapEnd(s, at(0, 0), cell, 8), const HuntCell(0, 0));
      expect(huntSnapEnd(s, at(3, 12), cell, 8), const HuntCell(3, 7));
      expect(huntSnapEnd(s, at(-4, 10), cell, 8), const HuntCell(0, 6));
      expect(huntCellAt(at(2, 5), cell, 8), const HuntCell(2, 5));
      expect(huntCellAt(const Offset(-5, 999), cell, 8), const HuntCell(7, 0));
    });
  });
}
