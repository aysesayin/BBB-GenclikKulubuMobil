import 'sudoku_rules.dart';
import 'sudoku_solver.dart';

/// Küçük, platformdan bağımsız rastgele sayı üreteci (xorshift32). Yalnız kaydırma ve XOR kullanır, sonuç her adımda 32
/// bite indirilir: telefonda ve webde aynı tohum aynı diziyi verir (herkese aynı gün aynı bulmaca).
class SudokuRng {
  SudokuRng(int seed) : _s = _start(seed) {
    for (var i = 0; i < 12; i++) {
      _next();
    }
  }

  int _s;

  static int _start(int seed) {
    final s = (seed ^ 0x9E3779B9) & 0xFFFFFFFF;
    return s == 0 ? 0x6D2B79F5 : s;
  }

  int _next() {
    var x = _s;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    return _s = x & 0xFFFFFFFF;
  }

  /// 0 ≤ sonuç < [max].
  int nextInt(int max) => _next() % max;

  /// Listeyi yerinde karıştırır (Fisher–Yates).
  void shuffle<T>(List<T> xs) {
    for (var i = xs.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final t = xs[i];
      xs[i] = xs[j];
      xs[j] = t;
    }
  }

  /// [n] elemanın karışık sırası.
  List<int> permutation(int n) {
    final xs = [for (var i = 0; i < n; i++) i];
    shuffle(xs);
    return xs;
  }
}

/// Günün bulmacası: çözüm ve verilen ipuçları (0 → boş kare).
class SudokuPuzzle {
  SudokuPuzzle({required List<int> solution, required List<int> givens})
    : solution = List.unmodifiable(solution),
      givens = List.unmodifiable(givens);

  final List<int> solution;
  final List<int> givens;

  int get clueCount => givens.where((v) => v != 0).length;
}

/// Günlük Mini Sudoku üreticisi. Geçerli bir temel ızgaraya tohumlu dönüşümler (rakam permütasyonu, bant içinde satır,
/// bant sırası, yığın içinde sütun, yığın sırası) uygulanır; sonra 180° simetrik kare çiftleri tohumlu sırayla silinir.
/// Bir çift ancak bulmacanın tek çözümü kalıyorsa (geri izlemeli çözücü) ve bulmaca tahminsiz, yalnız "tek aday"
/// adımlarıyla çözülebiliyorsa silinir. Hedef 14–18 ipucu; hedefe inilemezse sıradaki tohum denenir.
abstract final class SudokuGenerator {
  static const minClues = 14;
  static const maxClues = 18;
  static const _n = SudokuRules.size;

  /// Güne özgü bulmaca: aynı gün numarası her cihazda aynı bulmacayı verir.
  static SudokuPuzzle daily(int dayNumber) {
    for (var attempt = 0; ; attempt++) {
      final puzzle = _build(SudokuRng(dayNumber * 7919 + 104729 + attempt * 15485863));
      if (puzzle != null) return puzzle;
    }
  }

  /// Temel ızgara: satır r, sütun c → ((r·3 + r/2 + c) mod 6) + 1. Her satır, sütun ve 2×3 kutu 1–6'yı bir kez taşır.
  static List<int> baseGrid() => [
    for (var r = 0; r < _n; r++)
      for (var c = 0; c < _n; c++) (r * SudokuRules.boxCols + r ~/ SudokuRules.boxRows + c) % _n + 1,
  ];

  /// Çözümü dönüştürür: geçerli ızgara geçerli kalır.
  static List<int> solutionFor(SudokuRng rng) {
    final base = baseGrid();
    final digits = rng.permutation(_n); // rakam d → digits[d-1] + 1
    const bands = _n ~/ SudokuRules.boxRows; // 3 bant × 2 satır
    const stacks = _n ~/ SudokuRules.boxCols; // 2 yığın × 3 sütun
    final bandOrder = rng.permutation(bands);
    final rowOrder = [
      for (final band in bandOrder)
        for (final r in rng.permutation(SudokuRules.boxRows)) band * SudokuRules.boxRows + r,
    ];
    final stackOrder = rng.permutation(stacks);
    final colOrder = [
      for (final stack in stackOrder)
        for (final c in rng.permutation(SudokuRules.boxCols)) stack * SudokuRules.boxCols + c,
    ];
    return [
      for (var r = 0; r < _n; r++)
        for (var c = 0; c < _n; c++) digits[base[SudokuRules.indexOf(rowOrder[r], colOrder[c])] - 1] + 1,
    ];
  }

  static SudokuPuzzle? _build(SudokuRng rng) {
    final solution = solutionFor(rng);
    // Çift sayıda ipucu (simetrik çiftler): 14, 16 ya da 18.
    final target = minClues + 2 * rng.nextInt((maxClues - minClues) ~/ 2 + 1);
    final grid = List<int>.of(solution);
    var clues = SudokuRules.cells;
    // Her kare 180° karşılığıyla çift: (r, c) ↔ (5-r, 5-c). Çiftin küçük sıralı karesi temsilci.
    final pairs = rng.permutation(SudokuRules.cells ~/ 2);
    for (final i in pairs) {
      if (clues <= target) break;
      final j = SudokuRules.cells - 1 - i;
      final a = grid[i], b = grid[j];
      grid[i] = 0;
      grid[j] = 0;
      if (SudokuSolver.countSolutions(grid) == 1 && SudokuSolver.solveBySingles(grid) != null) {
        clues -= 2;
      } else {
        grid[i] = a;
        grid[j] = b;
      }
    }
    if (clues != target) return null;
    return SudokuPuzzle(solution: solution, givens: grid);
  }
}
