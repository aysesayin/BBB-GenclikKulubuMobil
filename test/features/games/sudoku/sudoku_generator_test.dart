import 'package:bbb_genclik_kulubu_app/features/games/sudoku/data/sudoku_generator.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/data/sudoku_rules.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/data/sudoku_solver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SudokuRules', () {
    test('kutular 2 satır × 3 sütun; her karenin 12 akranı var', () {
      expect(SudokuRules.boxOf(SudokuRules.indexOf(0, 0)), 0);
      expect(SudokuRules.boxOf(SudokuRules.indexOf(1, 2)), 0);
      expect(SudokuRules.boxOf(SudokuRules.indexOf(0, 3)), 1);
      expect(SudokuRules.boxOf(SudokuRules.indexOf(2, 0)), 2);
      expect(SudokuRules.boxOf(SudokuRules.indexOf(5, 5)), 5);
      for (var i = 0; i < SudokuRules.cells; i++) {
        // 5 satırda + 5 sütunda + kutudaki satır/sütun dışı 2 kare.
        expect(SudokuRules.peers[i], hasLength(12), reason: 'kare $i');
      }
      expect(SudokuRules.units, hasLength(18));
      for (final u in SudokuRules.units) {
        expect(u.toSet(), hasLength(6));
      }
    });

    test('çakışma: aynı satır, sütun ve kutudaki eş rakamlar; boşlar sayılmaz', () {
      final g = List.filled(SudokuRules.cells, 0);
      g[SudokuRules.indexOf(0, 0)] = 3;
      g[SudokuRules.indexOf(0, 5)] = 3; // aynı satır
      g[SudokuRules.indexOf(4, 1)] = 2;
      g[SudokuRules.indexOf(5, 1)] = 2; // aynı sütun ve kutu
      g[SudokuRules.indexOf(2, 2)] = 6; // tek başına
      expect(SudokuRules.conflicts(g), {
        SudokuRules.indexOf(0, 0),
        SudokuRules.indexOf(0, 5),
        SudokuRules.indexOf(4, 1),
        SudokuRules.indexOf(5, 1),
      });
      g[SudokuRules.indexOf(1, 1)] = 3; // (0,0) ile aynı kutu
      expect(SudokuRules.conflicts(g), contains(SudokuRules.indexOf(1, 1)));
    });

    test('temel ızgara geçerli bir çözüm', () {
      expect(SudokuRules.isSolved(SudokuGenerator.baseGrid()), isTrue);
      final broken = SudokuGenerator.baseGrid()..[0] = SudokuGenerator.baseGrid()[1];
      expect(SudokuRules.isSolved(broken), isFalse);
    });
  });

  group('SudokuRng', () {
    test('aynı tohum aynı dizi, farklı tohum farklı dizi; değerler aralıkta', () {
      List<int> seq(int seed) {
        final r = SudokuRng(seed);
        return [for (var i = 0; i < 40; i++) r.nextInt(1000)];
      }

      expect(seq(7), seq(7));
      expect(seq(7), isNot(seq(8)));
      expect(seq(0).every((v) => v >= 0 && v < 1000), isTrue);
      final p = SudokuRng(3).permutation(6);
      expect([...p]..sort(), [0, 1, 2, 3, 4, 5]);
    });

    test('bilinen tohumun dizisi sabit (platformlar arası aynı bulmaca)', () {
      final r = SudokuRng(2026);
      final a = [for (var i = 0; i < 6; i++) r.nextInt(1 << 30)];
      final again = SudokuRng(2026);
      expect([for (var i = 0; i < 6; i++) again.nextInt(1 << 30)], a);
      // 32 bit sınırı: değerler hiç negatif ya da 2^32'den büyük olmaz.
      final big = SudokuRng(-5);
      for (var i = 0; i < 200; i++) {
        final v = big.nextInt(1 << 32);
        expect(v, inInclusiveRange(0, 0xFFFFFFFF));
      }
    });
  });

  group('SudokuSolver', () {
    test('çözümün kendisi 1, boş ızgara çok, çelişkili ızgara 0 çözüm', () {
      final solution = SudokuGenerator.baseGrid();
      expect(SudokuSolver.countSolutions(solution), 1);
      expect(SudokuSolver.countSolutions(List.filled(SudokuRules.cells, 0)), 2);
      final bad = List.filled(SudokuRules.cells, 0)
        ..[0] = 1
        ..[1] = 1;
      expect(SudokuSolver.countSolutions(bad), 0);
      expect(SudokuSolver.solveBySingles(bad), isNull);
    });

    test('tek adaylarla çözer; iki çözümlü ızgarada takılır', () {
      final solution = SudokuGenerator.baseGrid();
      final one = List.of(solution)
        ..[0] = 0
        ..[14] = 0
        ..[35] = 0;
      expect(SudokuSolver.solveBySingles(one), solution);
      // Temel ızgarada (0,0)=1, (0,3)=4, (1,0)=4, (1,3)=1: dört kare boşalınca 1 ile 4 yer değiştirebilir (iki çözüm).
      final two = List.of(solution);
      for (final i in [
        SudokuRules.indexOf(0, 0),
        SudokuRules.indexOf(0, 3),
        SudokuRules.indexOf(1, 0),
        SudokuRules.indexOf(1, 3),
      ]) {
        two[i] = 0;
      }
      expect(SudokuSolver.countSolutions(two), 2);
      expect(SudokuSolver.solveBySingles(two), isNull);
    });
  });

  group('günlük bulmaca', () {
    test('365 gün: çözüm geçerli, ipuçları çözümle tutarlı, 14–18 ipucu, simetrik, tek çözüm, tahminsiz çözülür', () {
      for (var day = 300; day < 665; day++) {
        final p = SudokuGenerator.daily(day);
        expect(p.solution, hasLength(SudokuRules.cells));
        expect(p.givens, hasLength(SudokuRules.cells));
        expect(SudokuRules.isSolved(p.solution), isTrue, reason: 'gün $day çözüm');
        for (var i = 0; i < SudokuRules.cells; i++) {
          final g = p.givens[i];
          if (g != 0) expect(g, p.solution[i], reason: 'gün $day, kare $i');
          expect(g == 0, p.givens[SudokuRules.cells - 1 - i] == 0, reason: 'gün $day simetri, kare $i');
        }
        expect(p.clueCount, inInclusiveRange(SudokuGenerator.minClues, SudokuGenerator.maxClues), reason: 'gün $day');
        expect(SudokuSolver.countSolutions(p.givens), 1, reason: 'gün $day tek çözüm');
        expect(SudokuSolver.solveBySingles(p.givens), p.solution, reason: 'gün $day mantıkla çözülür');
        expect(SudokuRules.conflicts(p.givens), isEmpty, reason: 'gün $day');
      }
    });

    test('aynı gün aynı bulmaca; günler birbirinden farklı', () {
      expect(SudokuGenerator.daily(400).givens, SudokuGenerator.daily(400).givens);
      expect(SudokuGenerator.daily(400).solution, SudokuGenerator.daily(400).solution);
      final week = {for (var d = 400; d < 430; d++) SudokuGenerator.daily(d).givens.join()};
      expect(week, hasLength(30));
      final solutions = {for (var d = 400; d < 430; d++) SudokuGenerator.daily(d).solution.join()};
      expect(solutions.length, greaterThan(25));
    });

    test('ipucu sayıları aralığa yayılır', () {
      final counts = {for (var d = 0; d < 120; d++) SudokuGenerator.daily(d).clueCount};
      expect(counts, containsAll([14, 16, 18]));
    });
  });
}
