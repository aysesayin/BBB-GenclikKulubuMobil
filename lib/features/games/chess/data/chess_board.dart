import 'dart:typed_data';

/// Taş türü. Tahtadaki kodu [code]: beyazda artı (1–6), siyahta eksi (−1…−6), boş kare 0.
enum ChessPiece {
  pawn('p'),
  knight('n'),
  bishop('b'),
  rook('r'),
  queen('q'),
  king('k');

  const ChessPiece(this.letter);

  /// FEN / UCI harfi (küçük).
  final String letter;

  int get code => index + 1;

  /// Karedeki koddan taş türü; boş karede null.
  static ChessPiece? of(int cell) => cell == 0 ? null : values[cell.abs() - 1];
}

/// Tek hamle, tek tam sayıda: çıkış ve varış karesi (0 = a1 … 63 = h8), terfi taşı ve özel hamle türü.
extension type const ChessMove._(int _v) {
  const ChessMove(int from, int to, {int promotion = 0, int flag = quiet})
    : _v = from | (to << 6) | (promotion << 12) | (flag << 15);

  static const quiet = 0;

  /// Piyonun iki kare ilerlemesi (geçerken almaya açar).
  static const doublePush = 1;
  static const enPassant = 2;
  static const castleKing = 3;
  static const castleQueen = 4;

  int get from => _v & 63;
  int get to => (_v >> 6) & 63;

  /// Terfi taşının kodu ([ChessPiece.code]); terfi değilse 0.
  int get promotionCode => (_v >> 12) & 7;
  ChessPiece? get promotion => ChessPiece.of(promotionCode);
  int get flag => _v >> 15;
  bool get isCastle => flag == castleKing || flag == castleQueen;

  /// `e2e4`, `e7e8q`.
  String get uci => '${ChessBoard.nameOf(from)}${ChessBoard.nameOf(to)}${promotion?.letter ?? ''}';
}

/// Satranç tahtası: konum, sıra, rok hakları, geçerken alma karesi ve hamle üretimi. [make] / [unmake] konumu yerinde
/// değiştirir (telefonun arama derinliği için); oyunun bitişi ve beraberlikler `ChessGame`'de.
class ChessBoard {
  ChessBoard._(
    this._cells, {
    required this.whiteToMove,
    required this.castling,
    required this.epSquare,
    required this.halfmove,
    required this.fullmove,
  }) {
    for (var s = 0; s < 64; s++) {
      if (_cells[s] == _king) _whiteKing = s;
      if (_cells[s] == -_king) _blackKing = s;
    }
  }

  factory ChessBoard.initial() => ChessBoard.fromFen(startFen);

  /// Forsyth–Edwards gösteriminden konum. Biçim bozuksa ya da tarafların birer şahı yoksa [FormatException].
  factory ChessBoard.fromFen(String fen) {
    final parts = fen.trim().split(RegExp(r'\s+'));
    final rows = parts.first.split('/');
    if (rows.length != 8) throw FormatException('FEN', fen);
    final cells = Int8List(64);
    for (var i = 0; i < 8; i++) {
      var file = 0;
      for (final ch in rows[i].split('')) {
        final gap = int.tryParse(ch);
        if (gap != null) {
          file += gap;
          continue;
        }
        final piece = ChessPiece.values.where((p) => p.letter == ch.toLowerCase()).firstOrNull;
        if (piece == null || file > 7) throw FormatException('FEN', fen);
        cells[(7 - i) * 8 + file++] = ch == ch.toLowerCase() ? -piece.code : piece.code;
      }
      if (file != 8) throw FormatException('FEN', fen);
    }
    if (cells.where((c) => c == _king).length != 1 || cells.where((c) => c == -_king).length != 1) {
      throw FormatException('FEN', fen);
    }
    String part(int i, String fallback) => parts.length > i ? parts[i] : fallback;
    // Hak, şah ve kale yerindeyse geçerli.
    bool home(int king, int rook, int sign) => cells[king] == _king * sign && cells[rook] == _rook * sign;
    final rights = part(2, '-');
    return ChessBoard._(
      cells,
      whiteToMove: part(1, 'w') != 'b',
      castling:
          (rights.contains('K') && home(4, 7, 1) ? whiteKingSide : 0) |
          (rights.contains('Q') && home(4, 0, 1) ? whiteQueenSide : 0) |
          (rights.contains('k') && home(60, 63, -1) ? blackKingSide : 0) |
          (rights.contains('q') && home(60, 56, -1) ? blackQueenSide : 0),
      epSquare: squareOf(part(3, '-')) ?? -1,
      halfmove: int.tryParse(part(4, '0')) ?? 0,
      fullmove: int.tryParse(part(5, '1')) ?? 1,
    );
  }

  static const startFen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

  static const _pawn = 1, _knight = 2, _bishop = 3, _rook = 4, _queen = 5, _king = 6;

  /// [castling] bitleri.
  static const whiteKingSide = 1, whiteQueenSide = 2, blackKingSide = 4, blackQueenSide = 8;

  final Int8List _cells;
  bool whiteToMove;

  /// Kalan rok hakları (bit maskesi).
  int castling;

  /// Son hamle piyonun iki kare ilerlemesiyse atladığı kare; değilse −1.
  int epSquare;

  /// Son piyon hamlesi ya da alıştan beri yapılan yarım hamle sayısı (50 hamle kuralı).
  int halfmove;
  int fullmove;

  int _whiteKing = -1, _blackKing = -1;
  final List<int> _undo = [];

  /// Karedeki taşın kodu (0 boş, artı beyaz, eksi siyah).
  int operator [](int square) => _cells[square];

  int kingOf({required bool white}) => white ? _whiteKing : _blackKing;

  static int fileOf(int square) => square & 7;
  static int rankOf(int square) => square >> 3;

  /// 0 → `a1`, 63 → `h8`.
  static String nameOf(int square) => '${'abcdefgh'[fileOf(square)]}${rankOf(square) + 1}';

  /// `e4` → 28; geçersizse null.
  static int? squareOf(String name) {
    if (name.length != 2) return null;
    final file = 'abcdefgh'.indexOf(name[0]), rank = '12345678'.indexOf(name[1]);
    return file < 0 || rank < 0 ? null : rank * 8 + file;
  }

  // ── Önceden hesaplanan hedefler ───────────────────────────────────────────────────────────────────────────────

  static List<int> _jumps(int s, List<(int, int)> steps) => [
    for (final (df, dr) in steps)
      if (fileOf(s) + df case final f when f >= 0 && f < 8)
        if (rankOf(s) + dr case final r when r >= 0 && r < 8) r * 8 + f,
  ];

  static const _kingSteps = [(0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)];
  static final List<List<int>> _knightTo = List.generate(
    64,
    (s) => _jumps(s, const [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]),
  );
  static final List<List<int>> _kingTo = List.generate(64, (s) => _jumps(s, _kingSteps));

  /// Karenin 8 yönü (ilk 4'ü düz, son 4'ü çapraz), her biri tahtanın kenarına kadar.
  static final List<List<List<int>>> _rays = List.generate(
    64,
    (s) => [
      for (final (df, dr) in _kingSteps)
        [
          for (var i = 1; i < 8; i++) ..._jumps(s, [(df * i, dr * i)]),
        ],
    ],
  );

  /// Beyaz piyonun bu kareden aldığı kareler; siyahınki [_blackPawnTo].
  static final List<List<int>> _whitePawnTo = List.generate(64, (s) => _jumps(s, const [(-1, 1), (1, 1)]));
  static final List<List<int>> _blackPawnTo = List.generate(64, (s) => _jumps(s, const [(-1, -1), (1, -1)]));

  /// Bu kareden çıkan ya da buraya giren hamlede korunan rok hakları.
  static final List<int> _castleKeep = List.generate(
    64,
    (s) => switch (s) {
      0 => 15 & ~whiteQueenSide,
      4 => 15 & ~(whiteKingSide | whiteQueenSide),
      7 => 15 & ~whiteKingSide,
      56 => 15 & ~blackQueenSide,
      60 => 15 & ~(blackKingSide | blackQueenSide),
      63 => 15 & ~blackKingSide,
      _ => 15,
    },
  );

  // ── Tehdit ────────────────────────────────────────────────────────────────────────────────────────────────────

  /// [square] karesini [byWhite] tarafının bir taşı tehdit ediyor mu?
  bool isAttacked(int square, {required bool byWhite}) {
    final sign = byWhite ? 1 : -1;
    // Beyaz piyonun aldığı kareler, o kareden siyah piyonun gördükleridir (tersi de öyle).
    for (final s in (byWhite ? _blackPawnTo : _whitePawnTo)[square]) {
      if (_cells[s] == _pawn * sign) return true;
    }
    for (final s in _knightTo[square]) {
      if (_cells[s] == _knight * sign) return true;
    }
    for (final s in _kingTo[square]) {
      if (_cells[s] == _king * sign) return true;
    }
    final rays = _rays[square];
    for (var d = 0; d < 8; d++) {
      final slider = d < 4 ? _rook : _bishop;
      for (final s in rays[d]) {
        final c = _cells[s];
        if (c == 0) continue;
        if (c == slider * sign || c == _queen * sign) return true;
        break;
      }
    }
    return false;
  }

  /// Sıradaki taraf şah altında mı?
  bool get inCheck => isAttacked(kingOf(white: whiteToMove), byWhite: !whiteToMove);

  // ── Hamle üretimi ─────────────────────────────────────────────────────────────────────────────────────────────

  /// Kurallara uygun bütün hamleler (şahı açıkta bırakanlar elenir).
  List<ChessMove> legalMoves() => pseudoMoves()..retainWhere(isLegal);

  /// [pseudoMoves]'tan gelen hamle kendi şahını tehditte bırakmıyor mu?
  bool isLegal(ChessMove m) {
    final white = whiteToMove;
    make(m);
    final ok = !isAttacked(kingOf(white: white), byWhite: !white);
    unmake(m);
    return ok;
  }

  /// Taşların gidişine uyan hamleler; şahın açıkta kalması ayrıca denetlenir ([isLegal]). [capturesOnly]: yalnız alışlar
  /// ve terfiler.
  List<ChessMove> pseudoMoves({bool capturesOnly = false}) {
    final out = <ChessMove>[];
    final sign = whiteToMove ? 1 : -1;
    for (var s = 0; s < 64; s++) {
      final piece = _cells[s] * sign;
      if (piece <= 0) continue;
      switch (piece) {
        case _pawn:
          _pawnMoves(out, s, sign, capturesOnly);
        case _knight:
          _stepMoves(out, s, _knightTo[s], sign, capturesOnly);
        case _king:
          _stepMoves(out, s, _kingTo[s], sign, capturesOnly);
          if (!capturesOnly) _castles(out, s);
        default:
          for (var d = piece == _bishop ? 4 : 0; d < (piece == _rook ? 4 : 8); d++) {
            for (final to in _rays[s][d]) {
              final target = _cells[to] * sign;
              if (target > 0) break;
              if (target < 0 || !capturesOnly) out.add(ChessMove(s, to));
              if (target < 0) break;
            }
          }
      }
    }
    return out;
  }

  void _stepMoves(List<ChessMove> out, int s, List<int> targets, int sign, bool capturesOnly) {
    for (final to in targets) {
      final target = _cells[to] * sign;
      if (target < 0 || (target == 0 && !capturesOnly)) out.add(ChessMove(s, to));
    }
  }

  void _pawnMoves(List<ChessMove> out, int s, int sign, bool capturesOnly) {
    final rank = rankOf(s);
    final promotes = rank == (sign > 0 ? 6 : 1);
    void add(int to, [int flag = ChessMove.quiet]) {
      if (!promotes) return out.add(ChessMove(s, to, flag: flag));
      for (final p in const [_queen, _knight, _rook, _bishop]) {
        out.add(ChessMove(s, to, promotion: p));
      }
    }

    for (final to in (sign > 0 ? _whitePawnTo : _blackPawnTo)[s]) {
      if (_cells[to] * sign < 0) add(to);
      if (to == epSquare && _cells[to - 8 * sign] == -_pawn * sign) add(to, ChessMove.enPassant);
    }
    final one = s + 8 * sign;
    if (one < 0 || one > 63 || _cells[one] != 0) return;
    if (promotes || !capturesOnly) add(one);
    if (capturesOnly || rank != (sign > 0 ? 1 : 6)) return;
    final two = one + 8 * sign;
    if (_cells[two] == 0) add(two, ChessMove.doublePush);
  }

  /// Rok: hak duruyor, aradaki kareler boş, şah tehditte değil ve tehdit edilen kareden geçmiyor (vardığı kareyi
  /// [isLegal] denetler).
  void _castles(List<ChessMove> out, int king) {
    final white = whiteToMove;
    final kingSide = castling & (white ? whiteKingSide : blackKingSide) != 0;
    final queenSide = castling & (white ? whiteQueenSide : blackQueenSide) != 0;
    if (!kingSide && !queenSide) return;
    if (isAttacked(king, byWhite: !white)) return;
    if (kingSide && _cells[king + 1] == 0 && _cells[king + 2] == 0 && !isAttacked(king + 1, byWhite: !white)) {
      out.add(ChessMove(king, king + 2, flag: ChessMove.castleKing));
    }
    if (queenSide &&
        _cells[king - 1] == 0 &&
        _cells[king - 2] == 0 &&
        _cells[king - 3] == 0 &&
        !isAttacked(king - 1, byWhite: !white)) {
      out.add(ChessMove(king, king - 2, flag: ChessMove.castleQueen));
    }
  }

  // ── Hamleyi yap / geri al ─────────────────────────────────────────────────────────────────────────────────────

  void make(ChessMove m) {
    final from = m.from, to = m.to;
    final piece = _cells[from], captured = _cells[to];
    final white = piece > 0;
    _undo.add((captured + 6) | (castling << 4) | ((epSquare + 1) << 8) | (halfmove << 15));
    _cells[from] = 0;
    final promoted = m.promotionCode;
    _cells[to] = promoted == 0 ? piece : (white ? promoted : -promoted);
    switch (m.flag) {
      case ChessMove.enPassant:
        _cells[white ? to - 8 : to + 8] = 0;
      case ChessMove.castleKing:
        _cells[to - 1] = _cells[to + 1];
        _cells[to + 1] = 0;
      case ChessMove.castleQueen:
        _cells[to + 1] = _cells[to - 2];
        _cells[to - 2] = 0;
    }
    if (piece == _king) _whiteKing = to;
    if (piece == -_king) _blackKing = to;
    castling &= _castleKeep[from] & _castleKeep[to];
    epSquare = m.flag == ChessMove.doublePush ? (from + to) >> 1 : -1;
    halfmove = piece.abs() == _pawn || captured != 0 ? 0 : halfmove + 1;
    if (!white) fullmove++;
    whiteToMove = !whiteToMove;
  }

  /// Son yapılan [m] hamlesini geri alır.
  void unmake(ChessMove m) {
    final state = _undo.removeLast();
    final from = m.from, to = m.to;
    whiteToMove = !whiteToMove;
    final white = whiteToMove;
    if (!white) fullmove--;
    final piece = m.promotionCode == 0 ? _cells[to] : (white ? _pawn : -_pawn);
    _cells[from] = piece;
    _cells[to] = (state & 15) - 6;
    castling = (state >> 4) & 15;
    epSquare = ((state >> 8) & 127) - 1;
    halfmove = state >> 15;
    switch (m.flag) {
      case ChessMove.enPassant:
        _cells[white ? to - 8 : to + 8] = white ? -_pawn : _pawn;
      case ChessMove.castleKing:
        _cells[to + 1] = _cells[to - 1];
        _cells[to - 1] = 0;
      case ChessMove.castleQueen:
        _cells[to - 2] = _cells[to + 1];
        _cells[to + 1] = 0;
    }
    if (piece == _king) _whiteKing = from;
    if (piece == -_king) _blackKing = from;
  }

  // ── Metin ─────────────────────────────────────────────────────────────────────────────────────────────────────

  String get _placement {
    final b = StringBuffer();
    for (var r = 7; r >= 0; r--) {
      var gap = 0;
      for (var f = 0; f < 8; f++) {
        final c = _cells[r * 8 + f];
        if (c == 0) {
          gap++;
          continue;
        }
        if (gap > 0) b.write(gap);
        gap = 0;
        final letter = ChessPiece.of(c)!.letter;
        b.write(c > 0 ? letter.toUpperCase() : letter);
      }
      if (gap > 0) b.write(gap);
      if (r > 0) b.write('/');
    }
    return '$b';
  }

  String get _rights => castling == 0
      ? '-'
      : '${castling & whiteKingSide != 0 ? 'K' : ''}${castling & whiteQueenSide != 0 ? 'Q' : ''}'
            '${castling & blackKingSide != 0 ? 'k' : ''}${castling & blackQueenSide != 0 ? 'q' : ''}';

  String get fen =>
      '$_placement ${whiteToMove ? 'w' : 'b'} $_rights ${epSquare < 0 ? '-' : nameOf(epSquare)} $halfmove $fullmove';

  /// Üç kez tekrar kuralının konum kimliği: taşlar, sıra, rok hakları ve (gerçekten yapılabiliyorsa) geçerken alma.
  String get positionKey {
    final canTake = epSquare >= 0 && legalMoves().any((m) => m.flag == ChessMove.enPassant);
    return '$_placement ${whiteToMove ? 'w' : 'b'} $_rights ${canTake ? nameOf(epSquare) : '-'}';
  }

  /// İki taraf da kurallı hiçbir hamleyle mat edemez: şah–şah, şah + tek at ya da fil–şah, bütün filler aynı renk karede.
  bool get insufficientMaterial {
    var knights = 0, lightBishops = 0, darkBishops = 0;
    for (var s = 0; s < 64; s++) {
      switch (_cells[s].abs()) {
        case 0 || _king:
          break;
        case _knight:
          knights++;
        case _bishop:
          (fileOf(s) + rankOf(s)).isOdd ? lightBishops++ : darkBishops++;
        default:
          return false;
      }
    }
    if (knights == 0) return lightBishops == 0 || darkBishops == 0;
    return knights == 1 && lightBishops + darkBishops == 0;
  }
}
