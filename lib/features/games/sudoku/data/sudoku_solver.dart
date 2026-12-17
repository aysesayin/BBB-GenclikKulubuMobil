import 'sudoku_rules.dart';

/// Mini Sudoku çözücüleri: geri izlemeli sayaç (tek çözüm denetimi) ve yalnız "tek aday" adımlarıyla çözen mantık
/// çözücüsü (bulmacanın tahmin gerektirmediğini denetler).
abstract final class SudokuSolver {
  static const _n = SudokuRules.size;
  static const _cells = SudokuRules.cells;

  /// [grid]'in çözüm sayısı, en çok [limit] (tek çözüm denetimi için 2 yeter). Çelişkili ızgarada 0.
  static int countSolutions(List<int> grid, {int limit = 2}) {
    final cells = List<int>.of(grid);
    final rows = List.filled(_n, 0);
    final cols = List.filled(_n, 0);
    final boxes = List.filled(_n, 0);
    for (var i = 0; i < _cells; i++) {
      final v = cells[i];
      if (v == 0) continue;
      final bit = 1 << (v - 1);
      final r = SudokuRules.rowOf(i), c = SudokuRules.colOf(i), b = SudokuRules.boxOf(i);
      if ((rows[r] | cols[c] | boxes[b]) & bit != 0) return 0;
      rows[r] |= bit;
      cols[c] |= bit;
      boxes[b] |= bit;
    }
    var found = 0;

    void search() {
      // En az adaylı boş kare (MRV): dal sayısı küçük kalır.
      var best = -1;
      var bestMask = 0;
      var bestCount = _n + 1;
      for (var i = 0; i < _cells; i++) {
        if (cells[i] != 0) continue;
        final mask =
            SudokuRules.allDigits &
            ~(rows[SudokuRules.rowOf(i)] | cols[SudokuRules.colOf(i)] | boxes[SudokuRules.boxOf(i)]);
        final count = _bits(mask);
        if (count < bestCount) {
          best = i;
          bestMask = mask;
          bestCount = count;
          if (count <= 1) break;
        }
      }
      if (best < 0) {
        found++;
        return;
      }
      final r = SudokuRules.rowOf(best), c = SudokuRules.colOf(best), b = SudokuRules.boxOf(best);
      for (var d = 1; d <= _n && found < limit; d++) {
        final bit = 1 << (d - 1);
        if (bestMask & bit == 0) continue;
        cells[best] = d;
        rows[r] |= bit;
        cols[c] |= bit;
        boxes[b] |= bit;
        search();
        rows[r] &= ~bit;
        cols[c] &= ~bit;
        boxes[b] &= ~bit;
        cells[best] = 0;
      }
    }

    search();
    return found;
  }

  /// Yalnız "tek aday" (karede tek rakam kalır) ve "gizli tek" (birimde rakamın tek yeri kalır) adımlarıyla çözer;
  /// takılırsa ya da çelişkide null.
  static List<int>? solveBySingles(List<int> grid) {
    final cells = List<int>.of(grid);
    int candidates(int i) {
      var used = 0;
      for (final j in SudokuRules.peers[i]) {
        final v = cells[j];
        if (v != 0) used |= 1 << (v - 1);
      }
      return SudokuRules.allDigits & ~used;
    }

    var progress = true;
    while (progress) {
      progress = false;
      var empty = 0;
      for (var i = 0; i < _cells; i++) {
        if (cells[i] != 0) continue;
        empty++;
        final mask = candidates(i);
        if (mask == 0) return null;
        if (_bits(mask) == 1) {
          cells[i] = _lowest(mask);
          progress = true;
        }
      }
      if (empty == 0) return SudokuRules.isSolved(cells) ? cells : null;
      if (progress) continue;
      for (final unit in SudokuRules.units) {
        for (var d = 1; d <= _n; d++) {
          final bit = 1 << (d - 1);
          var spot = -1;
          var spots = 0;
          var placed = false;
          for (final i in unit) {
            if (cells[i] == d) {
              placed = true;
              break;
            }
            if (cells[i] == 0 && candidates(i) & bit != 0) {
              spot = i;
              spots++;
            }
          }
          if (placed) continue;
          if (spots == 0) return null;
          if (spots == 1) {
            cells[spot] = d;
            progress = true;
          }
        }
      }
    }
    return null;
  }

  static int _bits(int mask) {
    var n = 0;
    for (var m = mask; m != 0; m &= m - 1) {
      n++;
    }
    return n;
  }

  /// Maskedeki en küçük rakam.
  static int _lowest(int mask) {
    var d = 1;
    while (mask & (1 << (d - 1)) == 0) {
      d++;
    }
    return d;
  }
}
