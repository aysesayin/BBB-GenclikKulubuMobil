/// Mini Sudoku kuralları: 6×6 ızgara, kutular 2 satır × 3 sütun, rakamlar 1–6. Izgara 36 elemanlı düz liste
/// (satır satır); 0 → boş kare.
abstract final class SudokuRules {
  /// Kenardaki kare sayısı (aynı zamanda en büyük rakam).
  static const size = 6;

  /// Bir kutunun satır ve sütun sayısı.
  static const boxRows = 2;
  static const boxCols = 3;

  /// Izgaradaki kare sayısı.
  static const cells = size * size;

  /// Bütün rakamların bit maskesi (bit d-1 → rakam d).
  static const allDigits = (1 << size) - 1;

  static int rowOf(int index) => index ~/ size;
  static int colOf(int index) => index % size;

  /// Kutunun sırası: üstten alta bantlar (2 satır), soldan sağa yığınlar (3 sütun) → 0..5.
  static int boxOf(int index) => rowOf(index) ~/ boxRows * (size ~/ boxCols) + colOf(index) ~/ boxCols;

  static int indexOf(int row, int col) => row * size + col;

  /// [a] ile [b] aynı satırda, sütunda ya da kutuda (ve farklı kareler).
  static bool arePeers(int a, int b) =>
      a != b && (rowOf(a) == rowOf(b) || colOf(a) == colOf(b) || boxOf(a) == boxOf(b));

  /// Her karenin akranları (aynı satır, sütun ya da kutudaki öteki kareler).
  static final List<List<int>> peers = List.unmodifiable([
    for (var i = 0; i < cells; i++)
      List<int>.unmodifiable([
        for (var j = 0; j < cells; j++)
          if (arePeers(i, j)) j,
      ]),
  ]);

  /// Birimler: 6 satır, 6 sütun, 6 kutu; her biri 6 karenin sırası.
  static final List<List<int>> units = List.unmodifiable([
    for (var r = 0; r < size; r++) List<int>.unmodifiable([for (var c = 0; c < size; c++) indexOf(r, c)]),
    for (var c = 0; c < size; c++) List<int>.unmodifiable([for (var r = 0; r < size; r++) indexOf(r, c)]),
    for (var b = 0; b < size; b++)
      List<int>.unmodifiable([
        for (var i = 0; i < cells; i++)
          if (boxOf(i) == b) i,
      ]),
  ]);

  /// Aynı satırda, sütunda ya da kutuda aynı rakamı taşıyan dolu kareler.
  static Set<int> conflicts(List<int> grid) {
    final out = <int>{};
    for (var i = 0; i < cells; i++) {
      final v = grid[i];
      if (v == 0) continue;
      for (final j in peers[i]) {
        if (grid[j] == v) {
          out.add(i);
          break;
        }
      }
    }
    return out;
  }

  /// Izgara dolu ve her birimde 1–6 birer kez.
  static bool isSolved(List<int> grid) {
    if (grid.length != cells) return false;
    for (final unit in units) {
      var seen = 0;
      for (final i in unit) {
        final v = grid[i];
        if (v < 1 || v > size) return false;
        seen |= 1 << (v - 1);
      }
      if (seen != allDigits) return false;
    }
    return true;
  }
}
