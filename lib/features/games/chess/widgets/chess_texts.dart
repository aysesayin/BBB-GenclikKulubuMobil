import '../../../../l10n/l10n.dart';
import '../data/chess_board.dart';
import '../data/chess_engine.dart';
import '../data/chess_game.dart';
import '../view_model/chess_view_model.dart';

/// Satrancın ortak metinleri (ekran ve ekran okuyucu).
abstract final class ChessTexts {
  static String level(AppLocalizations l, ChessLevel v) => switch (v) {
    ChessLevel.easy => l.gameChessEasy,
    ChessLevel.medium => l.gameChessMedium,
    ChessLevel.hard => l.gameChessHard,
  };

  static String side(AppLocalizations l, ChessSide v) => switch (v) {
    ChessSide.white => l.gameChessWhite,
    ChessSide.black => l.gameChessBlack,
    ChessSide.random => l.gameChessRandom,
  };

  /// "beyaz at"; boş karede "boş".
  static String piece(AppLocalizations l, int code) => switch (ChessPiece.of(code)) {
    null => l.gameChessEmpty,
    final p => code > 0 ? l.gameChessWhitePiece(p.name) : l.gameChessBlackPiece(p.name),
  };

  /// "g1–f3". Sağdan sola dilde de soldan sağa okunur (yön işaretleriyle ayrılır).
  static String move(ChessMove m) => '\u2066${ChessBoard.nameOf(m.from)}–${ChessBoard.nameOf(m.to)}\u2069';

  /// Ekran okuyucu: "siyah at, g8, f6, alınan: beyaz piyon, Şah!".
  static String spokenMove(AppLocalizations l, ChessGame g) {
    final m = g.lastMove;
    if (m == null) return '';
    // Terfide oynayan taş piyondur, varış karesinde yeni taş durur.
    final mover = m.promotion == null ? g.board[m.to] : g.board[m.to].sign;
    final taken = g.lastCaptured;
    return [
      piece(l, mover),
      ChessBoard.nameOf(m.from),
      ChessBoard.nameOf(m.to),
      if (m.promotion != null) piece(l, g.board[m.to]),
      if (taken != 0) l.gameChessTaken(piece(l, taken)),
      if (g.inCheck && g.outcome == null) l.gameChessCheck,
    ].join(', ');
  }

  static String headline(AppLocalizations l, ChessViewModel vm) => switch ((vm.humanWon, vm.game.whiteWon)) {
    (true, _) => l.gameChessWin,
    (false, _) => l.gameChessLose,
    (null, true) => l.gameChessWhiteWon,
    (null, false) => l.gameChessBlackWon,
    _ => l.gameChessDraw,
  };

  static String? reason(AppLocalizations l, ChessOutcome? v) => switch (v) {
    ChessOutcome.checkmate => l.gameChessByMate,
    ChessOutcome.stalemate => l.gameChessByStalemate,
    ChessOutcome.insufficientMaterial => l.gameChessByMaterial,
    ChessOutcome.repetition => l.gameChessByRepetition,
    ChessOutcome.fiftyMoves => l.gameChessByFifty,
    null => null,
  };
}
