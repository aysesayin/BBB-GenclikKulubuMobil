import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_engine.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_game.dart';
import 'package:flutter_test/flutter_test.dart';

String? pick(String fen, ChessLevel level, {int seed = 1, Map<String, int> counts = const {}, int ms = 300}) =>
    pickChessMove(
      ChessEngineRequest(
        fen: fen,
        level: level,
        seed: seed,
        positionCounts: counts,
        timeLimit: Duration(milliseconds: ms),
      ),
    );

void main() {
  test('her düzey, her konumda kurala uygun hamle verir', () {
    const fens = [
      ChessBoard.startFen,
      'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
      '8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 b - - 0 1',
      '4r2k/8/8/8/8/3n4/8/R3K3 w Q - 0 1',
    ];
    for (final fen in fens) {
      final legal = {for (final m in ChessBoard.fromFen(fen).legalMoves()) m.uci};
      for (final level in ChessLevel.values) {
        for (var seed = 0; seed < 4; seed++) {
          expect(legal, contains(pick(fen, level, seed: seed, ms: 60)), reason: '$level $fen');
        }
      }
    }
  });

  test('hamle yoksa null; tek hamle varsa o', () {
    expect(pick('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1', ChessLevel.hard), isNull);
    expect(pick('rnbqkbnr/ppppp1pp/5p2/7Q/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 1 2', ChessLevel.easy), 'g7g6');
  });

  test('orta ve zor bir hamlede matı görür', () {
    for (final level in [ChessLevel.medium, ChessLevel.hard]) {
      expect(pick('6k1/5ppp/8/8/8/8/8/R3K3 w - - 0 1', level), 'a1a8', reason: '$level');
      expect(pick('r5k1/8/8/8/8/8/5PPP/6K1 b - - 0 1', level), 'a8a1', reason: '$level');
    }
  });

  test('zor iki hamlede matı bulur', () {
    // 1. Kh1–h8+ değil, iki kale merdiveni: hangi yolla olursa olsun dört yarım hamlede mat.
    final g = ChessGame(fen: '7k/8/8/8/8/8/R7/1R4K1 w - - 0 1');
    for (var i = 0; i < 9 && g.outcome == null; i++) {
      expect(g.playUci(pick(g.board.fen, ChessLevel.hard, counts: g.positionCounts)!), isTrue);
    }
    expect(g.outcome, ChessOutcome.checkmate);
    expect(g.whiteWon, isTrue);
  });

  test('açıktaki veziri alır; korunan piyon için vezirini vermez', () {
    expect(pick('4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1', ChessLevel.hard), 'e4d5');
    for (var seed = 0; seed < 5; seed++) {
      expect(pick('4k3/2p5/3p4/8/8/8/3Q4/4K3 w - - 0 1', ChessLevel.medium, seed: seed), isNot('d2d6'));
    }
  });

  test('öndeyken tekrarla berabere kalmaz', () {
    const fen = '7k/8/8/8/8/8/R7/1R4K1 w - - 0 1';
    final free = pick(fen, ChessLevel.hard)!;
    final b = ChessBoard.fromFen(fen);
    b.make(b.legalMoves().firstWhere((m) => m.uci == free));
    // Aynı hamle konumu üçüncü kez oluşturacaksa başka hamle seçer.
    expect(pick(fen, ChessLevel.hard, counts: {b.positionKey: 2}), isNot(free));
  });

  test('zor düzey kolayı yener', () {
    final g = ChessGame();
    var seed = 0;
    while (g.outcome == null && g.moves.length < 160) {
      final level = g.whiteToMove ? ChessLevel.hard : ChessLevel.easy;
      g.playUci(pick(g.board.fen, level, seed: seed++, counts: g.positionCounts, ms: 40)!);
    }
    expect(g.outcome, ChessOutcome.checkmate, reason: g.board.fen);
    expect(g.whiteWon, isTrue);
  });
}
