import 'dart:math' as math;

/// Karoların kaydığı yön.
enum MergeDirection { up, down, left, right }

/// Tahtadaki karo. [id] karo kaydıkça aynı kalır: ekran karoyu eski yerinden yeni yerine kaydırır.
class MergeTile {
  const MergeTile({required this.id, required this.value, required this.cell, this.from = MergeTileOrigin.slid});

  final int id;
  final int value;

  /// Kare: satır × 4 + sütun (0 sol üst).
  final int cell;
  final MergeTileOrigin from;

  int get row => cell ~/ MergeBoard.size;
  int get col => cell % MergeBoard.size;
}

/// Karonun son hamledeki hâli.
enum MergeTileOrigin {
  /// Kaydı ya da yerinde kaldı.
  slid,

  /// Yeni geldi (2 ya da 4).
  spawned,

  /// İki karonun birleşmesiyle oluştu.
  merged,

  /// Birleşip kayboldu: yalnız kayma çizilsin diye bir sonraki hamleye kadar listede durur.
  absorbed,
}

/// 2048 tahtası: 4×4, kaydırınca karolar kenara yığılır, yan yana gelen eşitler bir kez birleşir. Her geçerli hamleden
/// sonra boş bir kareye 2 (onda dokuz) ya da 4 gelir.
class MergeBoard {
  MergeBoard({math.Random? random}) : _random = random ?? math.Random();

  /// Kayıttan ya da testten: 16 kare (0 boş), satır satır.
  factory MergeBoard.of(List<int> cells, {int score = 0, math.Random? random}) {
    assert(cells.length == cellCount);
    final b = MergeBoard(random: random).._score = score;
    for (final (i, v) in cells.indexed) {
      if (v > 0) b._tiles.add(MergeTile(id: b._nextId++, value: v, cell: i));
    }
    return b;
  }

  static const size = 4;
  static const cellCount = size * size;

  /// Kazandıran karo.
  static const goal = 2048;

  final math.Random _random;
  List<MergeTile> _tiles = [];
  int _score = 0;
  int _nextId = 0;

  int get score => _score;

  /// Çizilecek karolar: [MergeTileOrigin.absorbed] olanlar önce (yeni karonun altında kalır).
  List<MergeTile> get tiles => List.unmodifiable(_tiles);

  /// Kare değerleri (0 boş), satır satır.
  List<int> get cells {
    final out = List.filled(cellCount, 0);
    for (final t in _tiles) {
      if (t.from != MergeTileOrigin.absorbed) out[t.cell] = t.value;
    }
    return out;
  }

  int get highest => cells.fold(0, math.max);

  /// Yeni oyun: boş tahtaya iki karo.
  void start() {
    _tiles = [];
    _score = 0;
    spawn();
    spawn();
  }

  /// Boş bir kareye yeni karo; yer yoksa null.
  MergeTile? spawn() {
    final now = cells;
    final empty = [
      for (var i = 0; i < cellCount; i++)
        if (now[i] == 0) i,
    ];
    if (empty.isEmpty) return null;
    final tile = MergeTile(
      id: _nextId++,
      cell: empty[_random.nextInt(empty.length)],
      value: _random.nextInt(10) == 0 ? 4 : 2,
      from: MergeTileOrigin.spawned,
    );
    _tiles = [..._tiles, tile];
    return tile;
  }

  /// [line] numaralı sıranın kareleri, karoların yığıldığı kenardan başlayarak.
  static List<int> _line(MergeDirection d, int line) => [
    for (var i = 0; i < size; i++)
      switch (d) {
        MergeDirection.left => line * size + i,
        MergeDirection.right => line * size + (size - 1 - i),
        MergeDirection.up => i * size + line,
        MergeDirection.down => (size - 1 - i) * size + line,
      },
  ];

  /// Karoları kaydırır ve birleştirir (yeni karo eklemez). Hiçbir karo oynamadıysa null, yoksa kazanılan puan.
  int? slide(MergeDirection direction) {
    final byCell = {
      for (final t in _tiles)
        if (t.from != MergeTileOrigin.absorbed) t.cell: t,
    };
    final absorbed = <MergeTile>[], kept = <MergeTile>[];
    var gained = 0;
    var moved = false;
    for (var l = 0; l < size; l++) {
      final line = _line(direction, l);
      final waiting = [for (final c in line) ?byCell[c]];
      var slot = 0;
      for (var i = 0; i < waiting.length; i++) {
        final t = waiting[i], target = line[slot++];
        final pair = i + 1 < waiting.length && waiting[i + 1].value == t.value ? waiting[++i] : null;
        if (pair == null) {
          moved |= t.cell != target;
          kept.add(MergeTile(id: t.id, value: t.value, cell: target));
          continue;
        }
        moved = true;
        gained += t.value * 2;
        for (final old in [t, pair]) {
          absorbed.add(MergeTile(id: old.id, value: old.value, cell: target, from: MergeTileOrigin.absorbed));
        }
        kept.add(MergeTile(id: _nextId++, value: t.value * 2, cell: target, from: MergeTileOrigin.merged));
      }
    }
    if (!moved) return null;
    _tiles = [...absorbed, ...kept];
    _score += gained;
    return gained;
  }

  /// Yapılabilecek hamle var mı: boş kare ya da yan yana iki eşit karo.
  bool get canMove {
    final c = cells;
    for (var i = 0; i < cellCount; i++) {
      if (c[i] == 0) return true;
      if (i % size < size - 1 && c[i] == c[i + 1]) return true;
      if (i + size < cellCount && c[i] == c[i + size]) return true;
    }
    return false;
  }
}
