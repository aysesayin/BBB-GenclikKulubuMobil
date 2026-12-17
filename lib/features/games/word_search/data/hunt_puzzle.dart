import 'package:flutter/foundation.dart';

import 'hunt_themes.dart';

/// Izgarada bir hücre (satır, sütun; 0'dan).
@immutable
class HuntCell {
  const HuntCell(this.row, this.col);

  final int row, col;

  @override
  bool operator ==(Object other) => other is HuntCell && other.row == row && other.col == col;

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => '($row,$col)';
}

/// Kelimenin yazılış yönü: soldan sağa, yukarıdan aşağıya, sağ alta, sağ üste (ters yön yok).
enum HuntDir {
  right(0, 1),
  down(1, 0),
  downRight(1, 1),
  upRight(-1, 1);

  const HuntDir(this.dr, this.dc);

  final int dr, dc;
}

/// Izgaraya yerleşmiş kelime.
@immutable
class HuntPlacement {
  const HuntPlacement({required this.word, required this.start, required this.dir});

  final String word;
  final HuntCell start;
  final HuntDir dir;

  int get length => word.length;

  HuntCell get end => HuntCell(start.row + dir.dr * (length - 1), start.col + dir.dc * (length - 1));

  List<HuntCell> get cells => [
    for (var i = 0; i < length; i++) HuntCell(start.row + dir.dr * i, start.col + dir.dc * i),
  ];

  /// Seçim bu kelime mi (iki uç, hangi sırayla seçildiği fark etmez).
  bool matches(HuntCell a, HuntCell b) => (a == start && b == end) || (a == end && b == start);
}

/// Günün bulmacası: tema, dil, [size]×[size] harf (satır satır) ve yerleşen kelimeler (listede gösterilen sırayla).
@immutable
class HuntPuzzle {
  const HuntPuzzle({
    required this.theme,
    required this.language,
    required this.size,
    required this.letters,
    required this.placements,
  });

  final HuntTheme theme;

  /// `tr` ya da `en`.
  final String language;
  final int size;

  /// `size * size` harf, satır satır.
  final List<String> letters;
  final List<HuntPlacement> placements;

  String letterAt(HuntCell c) => letters[c.row * size + c.col];

  bool contains(HuntCell c) => c.row >= 0 && c.col >= 0 && c.row < size && c.col < size;

  /// [a]'dan [b]'ye düz çizgi (yatay, dikey ya da tam çapraz; iki uç farklı) mı.
  static bool isLine(HuntCell a, HuntCell b) {
    final dr = b.row - a.row;
    final dc = b.col - a.col;
    if (dr == 0 && dc == 0) return false;
    return dr == 0 || dc == 0 || dr.abs() == dc.abs();
  }

  /// [a]'dan [b]'ye düz çizginin hücreleri ([isLine] değilse boş).
  static List<HuntCell> lineCells(HuntCell a, HuntCell b) {
    if (!isLine(a, b)) return const [];
    final dr = (b.row - a.row).sign;
    final dc = (b.col - a.col).sign;
    final n = (b.row - a.row).abs() > (b.col - a.col).abs() ? (b.row - a.row).abs() : (b.col - a.col).abs();
    return [for (var i = 0; i <= n; i++) HuntCell(a.row + dr * i, a.col + dc * i)];
  }

  /// [word] ızgarada kaç kez geçiyor: sekiz yönün hepsinde (tersten okunuş da sayılır).
  static int occurrences(List<String> letters, int size, String word) {
    final chars = word.split('');
    var count = 0;
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        if (letters[r * size + c] != chars.first) continue;
        for (var dr = -1; dr <= 1; dr++) {
          for (var dc = -1; dc <= 1; dc++) {
            if (dr == 0 && dc == 0) continue;
            var ok = true;
            for (var i = 1; i < chars.length && ok; i++) {
              final rr = r + dr * i;
              final cc = c + dc * i;
              ok = rr >= 0 && cc >= 0 && rr < size && cc < size && letters[rr * size + cc] == chars[i];
            }
            if (ok) count++;
          }
        }
      }
    }
    return count;
  }
}
