import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_game.dart';
import 'package:flutter_test/flutter_test.dart';

ChessGame play(String moves, {String fen = ChessBoard.startFen}) {
  final g = ChessGame(fen: fen);
  for (final m in moves.split(' ').where((m) => m.isNotEmpty)) {
    expect(g.playUci(m), isTrue, reason: m);
  }
  return g;
}

void main() {
  test('çoban matı: mat, kazanan beyaz, başka hamle yok', () {
    final g = play('e2e4 e7e5 d1h5 b8c6 f1c4 g8f6 h5f7');
    expect(g.outcome, ChessOutcome.checkmate);
    expect(g.outcome!.isDraw, isFalse);
    expect(g.whiteWon, isTrue);
    expect(g.inCheck, isTrue);
    expect(g.legalMoves, isEmpty);
    expect(g.playUci('e8f7'), isFalse);
    expect(g.capturedBy(white: true), [-ChessPiece.pawn.code]);
  });

  test('en kısa mat: kazanan siyah', () {
    final g = play('f2f3 e7e5 g2g4 d8h4');
    expect(g.outcome, ChessOutcome.checkmate);
    expect(g.whiteWon, isFalse);
  });

  test('şah: oyun sürer', () {
    final g = play('e2e4 f7f6 d1h5');
    expect(g.inCheck, isTrue);
    expect(g.outcome, isNull);
    expect({for (final m in g.legalMoves) m.uci}, {'g7g6'});
  });

  test('pat berabere', () {
    final g = play('f7g6', fen: '7k/5Q2/8/8/8/8/8/K7 w - - 0 1');
    expect(g.inCheck, isFalse);
    expect(g.outcome, ChessOutcome.stalemate);
    expect(g.outcome!.isDraw, isTrue);
    expect(g.whiteWon, isNull);
  });

  test('yetersiz taş', () {
    const drawn = [
      '4k3/8/8/8/8/8/8/4K3 w - - 0 1',
      '4k3/8/8/8/8/8/8/4KN2 w - - 0 1',
      '4kb2/8/8/8/8/8/8/4K3 w - - 0 1',
      '4kb2/8/8/8/8/8/8/2B1K3 w - - 0 1', // iki fil de koyu karede
    ];
    for (final fen in drawn) {
      expect(ChessGame(fen: fen).outcome, ChessOutcome.insufficientMaterial, reason: fen);
    }
    const playable = [
      '4kb2/8/8/8/8/8/8/4KB2 w - - 0 1', // filler farklı renk karede
      '4k3/8/8/8/8/8/8/4KNN1 w - - 0 1',
      '4kn2/8/8/8/8/8/8/4KN2 w - - 0 1',
      '4k3/p7/8/8/8/8/8/4K3 w - - 0 1',
      '4k3/8/8/8/8/8/8/R3K3 w - - 0 1',
    ];
    for (final fen in playable) {
      expect(ChessGame(fen: fen).outcome, isNull, reason: fen);
    }
    // Son taş alınınca oyun kendiliğinden biter.
    expect(play('e1f1', fen: '4k3/8/8/8/8/8/8/4Kr2 w - - 0 1').outcome, ChessOutcome.insufficientMaterial);
  });

  group('üç kez tekrar', () {
    test('başlangıç konumu üçüncü kez oluşunca berabere', () {
      final g = play('g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1');
      expect(g.outcome, isNull);
      expect(g.playUci('f6g8'), isTrue);
      expect(g.outcome, ChessOutcome.repetition);
    });

    test('rok hakkı farklı konum aynı sayılmaz', () {
      // Beyaz şah gidip gelince hak biter: taşlar aynı, konum değil.
      const fen = '4k3/8/8/8/8/8/8/4K2R w K - 0 1';
      final g = play('e1e2 e8e7 e2e1 e7e8 e1e2 e8e7 e2e1 e7e8', fen: fen);
      expect(g.outcome, isNull);
      play('e1e2 e8e7 e2e1 e7e8 e1e2 e8e7 e2e1 e7e8 e1e2', fen: fen);
      expect(g.playUci('e1e2'), isTrue);
      expect(g.outcome, ChessOutcome.repetition);
    });

    test('yapılamayan geçerken alma konumu değiştirmez', () {
      // e2e4 sonrası d4'te siyah piyon yok: e3 karesi konum kimliğine girmez.
      final after = ChessBoard.fromFen('4k3/8/8/8/4P3/8/8/4K3 b - e3 0 1');
      expect(after.positionKey, '4k3/8/8/8/4P3/8/8/4K3 b - -');
      final can = ChessBoard.fromFen('4k3/8/8/8/3pP3/8/8/4K3 b - e3 0 1');
      expect(can.positionKey, endsWith('e3'));
    });
  });

  test('50 hamle kuralı: 100. yarım hamlede berabere, mat ise mat', () {
    final g = play('h1h2', fen: '4k3/8/8/8/8/8/8/4K2R w - - 98 80');
    expect(g.outcome, isNull);
    expect(g.playUci('e8e7'), isTrue);
    expect(g.outcome, ChessOutcome.fiftyMoves);
    expect(play('a1a8', fen: '6k1/5ppp/8/8/8/8/8/R3K3 w - - 99 80').outcome, ChessOutcome.checkmate);
    // Piyon hamlesi sayacı sıfırlar.
    expect(play('a2a3', fen: '4k3/8/8/8/8/8/P7/4K2R w - - 99 80').outcome, isNull);
  });

  test('geri alma: konum, alınan taş, bitiş ve tekrar sayısı eski hâline döner', () {
    final g = play('e2e4 d7d5 e4d5');
    expect(g.capturedBy(white: true), [-1]);
    expect(g.undo(), isTrue);
    expect(g.capturedBy(white: true), isEmpty);
    expect(g.board.fen, 'rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2');
    expect(g.moves.map((m) => m.uci), ['e2e4', 'd7d5']);

    final mate = play('f2f3 e7e5 g2g4 d8h4')..undo();
    expect(mate.outcome, isNull);
    expect(mate.legalMoves, isNotEmpty);

    final start = ChessGame();
    expect(start.undo(), isFalse);
  });

  test('geçerken alınan piyon alınanlara yazılır', () {
    final g = play('e2e4 a7a6 e4e5 d7d5 e5d6');
    expect(g.capturedBy(white: true), [-1]);
    expect(g.capturedBy(white: false), isEmpty);
  });

  test('kurala uymayan hamle oynanmaz', () {
    final g = ChessGame();
    expect(g.playUci('e2e5'), isFalse);
    expect(g.playUci('e7e5'), isFalse);
    expect(g.moves, isEmpty);
  });
}
