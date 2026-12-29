import 'chess_board.dart';

/// Oyunun bitiş nedeni.
enum ChessOutcome {
  /// Şah mat: sıradaki taraf kaybetti.
  checkmate,

  /// Pat: şah altında değil ama hamlesi yok.
  stalemate,

  /// Mat edecek taş kalmadı.
  insufficientMaterial,

  /// Aynı konum üçüncü kez oluştu.
  repetition,

  /// 50 hamledir piyon oynanmadı, taş alınmadı.
  fiftyMoves;

  bool get isDraw => this != checkmate;
}

/// Bir satranç oyunu: hamle geçmişi, geri alma ve bitiş. Üç kez tekrar ve 50 hamle kuralı kendiliğinden uygulanır
/// (oyuncunun istemesi beklenmez).
class ChessGame {
  ChessGame({String fen = ChessBoard.startFen}) : board = ChessBoard.fromFen(fen) {
    _keys.add(board.positionKey);
    _refresh();
  }

  final ChessBoard board;
  final List<ChessMove> _moves = [];

  /// Her yarım hamlede alınan taşın kodu (yoksa 0).
  final List<int> _captured = [];

  /// Başlangıç dahil her konumun kimliği ([ChessBoard.positionKey]).
  final List<String> _keys = [];

  late List<ChessMove> _legal;
  late bool _inCheck;
  ChessOutcome? _outcome;

  List<ChessMove> get moves => List.unmodifiable(_moves);
  ChessMove? get lastMove => _moves.lastOrNull;

  /// Son hamlede alınan taşın kodu; alınmadıysa 0.
  int get lastCaptured => _captured.lastOrNull ?? 0;

  /// Sıradaki tarafın yapabileceği hamleler; oyun bittiyse boş.
  List<ChessMove> get legalMoves => _outcome == null ? _legal : const [];
  bool get inCheck => _inCheck;
  ChessOutcome? get outcome => _outcome;
  bool get whiteToMove => board.whiteToMove;

  /// Kazanan beyaz mı? Oyun sürüyorsa ya da berabereyse null.
  bool? get whiteWon => _outcome == ChessOutcome.checkmate ? !board.whiteToMove : null;

  /// Tarafların aldığı taşların kodları (rakibin rengiyle), alınış sırasıyla.
  List<int> capturedBy({required bool white}) => [
    for (final c in _captured)
      if (c != 0 && (c < 0) == white) c,
  ];

  /// Konumun şimdiye dek kaç kez oluştuğu (telefon tekrarla berabere kalmayı buradan bilir).
  Map<String, int> get positionCounts {
    final counts = <String, int>{};
    for (final k in _keys) {
      counts[k] = (counts[k] ?? 0) + 1;
    }
    return counts;
  }

  /// [from] karesindeki taşın hamleleri (terfide dört hamle de).
  Iterable<ChessMove> movesFrom(int from) => legalMoves.where((m) => m.from == from);

  /// Hamle kurallara uygunsa yapılır.
  bool play(ChessMove move) {
    if (!legalMoves.contains(move)) return false;
    final taken = move.flag == ChessMove.enPassant ? (whiteToMove ? -1 : 1) : board[move.to];
    board.make(move);
    _moves.add(move);
    _captured.add(taken);
    _keys.add(board.positionKey);
    _refresh();
    return true;
  }

  /// `e2e4` biçimindeki hamle (kayıttan oyunu yeniden kurmak için).
  bool playUci(String uci) {
    final move = legalMoves.where((m) => m.uci == uci).firstOrNull;
    return move != null && play(move);
  }

  /// Son yarım hamleyi geri alır; hamle yoksa false.
  bool undo() {
    if (_moves.isEmpty) return false;
    board.unmake(_moves.removeLast());
    _captured.removeLast();
    _keys.removeLast();
    _refresh();
    return true;
  }

  void _refresh() {
    _legal = board.legalMoves();
    _inCheck = board.inCheck;
    // Mat önce gelir: 100. yarım hamlede yapılan mat beraberlik değildir.
    _outcome = _legal.isEmpty
        ? (_inCheck ? ChessOutcome.checkmate : ChessOutcome.stalemate)
        : board.insufficientMaterial
        ? ChessOutcome.insufficientMaterial
        : _keys.where((k) => k == _keys.last).length >= 3
        ? ChessOutcome.repetition
        : board.halfmove >= 100
        ? ChessOutcome.fiftyMoves
        : null;
  }
}
