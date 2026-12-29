import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_board.dart';
import 'package:flutter_test/flutter_test.dart';

int sq(String name) => ChessBoard.squareOf(name)!;

/// [depth] yarım hamledeki bütün oyun yollarının sayısı: hamle üretiminin bilinen değerlerle denetimi.
int perft(ChessBoard b, int depth) {
  final moves = b.legalMoves();
  if (depth == 1) return moves.length;
  var n = 0;
  for (final m in moves) {
    b.make(m);
    n += perft(b, depth - 1);
    b.unmake(m);
  }
  return n;
}

void main() {
  Set<String> ucis(String fen) => {for (final m in ChessBoard.fromFen(fen).legalMoves()) m.uci};

  group('hamle sayıları (perft) bilinen değerlerle aynı', () {
    // Değerler satranç programlarının ortak denetim konumlarından (chessprogramming.org, Perft Results).
    const positions = {
      'başlangıç': (ChessBoard.startFen, [20, 400, 8902, 197281]),
      'rok, geçerken alma, açmaz': (
        'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
        [48, 2039, 97862],
      ),
      'kale oyunsonu, geçerken alma açmazı': ('8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1', [14, 191, 2812, 43238]),
      'terfi ve şah altında rok': ('r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1', [6, 264, 9467]),
      'alarak terfi': ('rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8', [44, 1486, 62379]),
      'orta oyun': ('r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10', [46, 2079, 89890]),
    };
    for (final MapEntry(key: name, value: (fen, counts)) in positions.entries) {
      test(name, () {
        final b = ChessBoard.fromFen(fen);
        for (final (i, expected) in counts.indexed) {
          expect(perft(b, i + 1), expected, reason: 'derinlik ${i + 1}');
        }
        // Yap / geri al konumu bozmaz.
        expect(b.fen, fen);
      });
    }
  });

  test('kare adları', () {
    expect(ChessBoard.nameOf(0), 'a1');
    expect(ChessBoard.nameOf(63), 'h8');
    expect(sq('e4'), 28);
    expect(ChessBoard.squareOf('i9'), isNull);
    expect(ChessBoard.squareOf('-'), isNull);
  });

  test('bozuk FEN kabul edilmez', () {
    for (final fen in [
      '',
      '8/8/8/8/8/8/8/8 w - - 0 1',
      'x7/8/8/8/8/8/8/8 w - -',
      'k7/8/8/8/8/8/8 w - -',
      'k7/8/8/8/8/8/8/KK6 w - -',
    ]) {
      expect(() => ChessBoard.fromFen(fen), throwsFormatException, reason: fen);
    }
  });

  group('rok', () {
    test('iki yana da yapılır; kale yer değiştirir ve geri alınır', () {
      const fen = 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1';
      final b = ChessBoard.fromFen(fen);
      final short = b.legalMoves().firstWhere((m) => m.uci == 'e1g1');
      expect(short.flag, ChessMove.castleKing);
      b.make(short);
      expect(b.fen, 'r3k2r/8/8/8/8/8/8/R4RK1 b kq - 1 1');
      final long = b.legalMoves().where((m) => m.uci == 'e8c8').single;
      b.make(long);
      expect(b.fen, '2kr3r/8/8/8/8/8/8/R4RK1 w - - 2 2');
      b
        ..unmake(long)
        ..unmake(short);
      expect(b.fen, fen);
    });

    test('şah altındayken, tehdit edilen kareden geçerek ya da o kareye rok yapılmaz', () {
      expect(ucis('4k3/8/8/8/8/8/4r3/R3K2R w KQ - 0 1'), isNot(contains('e1g1'))); // şah altında
      final passing = ucis('3rk3/8/8/8/8/8/8/R3K2R w KQ - 0 1'); // d1 tehditte
      expect(passing, isNot(contains('e1c1')));
      expect(passing, contains('e1g1'));
      expect(ucis('4k1r1/8/8/8/8/8/8/R3K2R w KQ - 0 1'), isNot(contains('e1g1'))); // g1 tehditte
      // b1'in tehdit altında olması uzun roku engellemez (şah oradan geçmez).
      expect(ucis('1r2k3/8/8/8/8/8/8/R3K2R w KQ - 0 1'), contains('e1c1'));
    });

    test('arada taş varken ya da hak bitince yapılmaz', () {
      expect(ucis('4k3/8/8/8/8/8/8/RN2K1NR w KQ - 0 1'), isNot(anyOf(contains('e1g1'), contains('e1c1'))));
      final b = ChessBoard.fromFen('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1');
      for (final uci in ['h1h2', 'e8e7', 'h2h1', 'e7e8']) {
        b.make(b.legalMoves().firstWhere((m) => m.uci == uci));
      }
      final after = {for (final m in b.legalMoves()) m.uci};
      expect(after, isNot(contains('e1g1')));
      expect(after, contains('e1c1'));
    });

    test('kale alınınca hak gider', () {
      final b = ChessBoard.fromFen('r3k2r/8/8/8/8/8/6b1/R3K2R b KQkq - 0 1');
      b.make(b.legalMoves().firstWhere((m) => m.uci == 'g2h1'));
      expect(b.fen, 'r3k2r/8/8/8/8/8/8/R3K2b w Qkq - 0 2');
    });
  });

  group('geçerken alma', () {
    test('yalnız iki kare ilerlemeden hemen sonra; alınan piyon kalkar', () {
      final b = ChessBoard.fromFen('4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1');
      b.make(b.legalMoves().firstWhere((m) => m.uci == 'd7d5'));
      expect(b.epSquare, sq('d6'));
      final take = b.legalMoves().firstWhere((m) => m.uci == 'e5d6');
      expect(take.flag, ChessMove.enPassant);
      b.make(take);
      expect(b[sq('d5')], 0);
      expect(b.fen, '4k3/8/3P4/8/8/8/8/4K3 b - - 0 2');
      b.unmake(take);
      expect(b[sq('d5')], -ChessPiece.pawn.code);
      // Araya başka hamle girerse hak biter.
      for (final uci in ['e1e2', 'e8e7']) {
        b.make(b.legalMoves().firstWhere((m) => m.uci == uci));
      }
      expect({for (final m in b.legalMoves()) m.uci}, isNot(contains('e5d6')));
    });

    test('şahı açığa çıkarıyorsa yapılmaz (iki piyon da sıradan kalkar)', () {
      expect(ucis('4k3/8/8/K2pP2r/8/8/8/8 w - d6 0 2'), isNot(contains('e5d6')));
      expect(ucis('4k3/8/8/3pP2r/K7/8/8/8 w - d6 0 2'), contains('e5d6'));
    });
  });

  test('piyon son sırada dört taştan birine terfi eder; terfisiz ilerleyemez', () {
    final moves = ucis('3r3k/4P3/8/8/8/8/8/4K3 w - - 0 1').where((m) => m.startsWith('e7')).toSet();
    expect(moves, {'e7e8q', 'e7e8r', 'e7e8b', 'e7e8n', 'e7d8q', 'e7d8r', 'e7d8b', 'e7d8n'});
    final b = ChessBoard.fromFen('7k/8/8/8/8/8/p7/7K b - - 0 1');
    final knight = b.legalMoves().firstWhere((m) => m.uci == 'a2a1n');
    b.make(knight);
    expect(b[0], -ChessPiece.knight.code);
    b.unmake(knight);
    expect(b[sq('a2')], -ChessPiece.pawn.code);
  });

  test('açmazdaki taş şahı açıkta bırakamaz; şah altında yalnız şahı kurtaran hamle yapılır', () {
    // e2'deki fil, e8'deki kaleyle şahı arasında.
    expect(ucis('4r2k/8/8/8/8/8/4B3/4K3 w - - 0 1').where((m) => m.startsWith('e2')), isEmpty);
    // Çifte şahta yalnız şah oynar.
    final double = ucis('4r2k/8/8/8/8/3n4/8/R3K3 w Q - 0 1');
    expect(double.every((m) => m.startsWith('e1')), isTrue);
  });
}
