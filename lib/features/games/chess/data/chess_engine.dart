import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'chess_board.dart';

/// Telefonun oyun gücü.
enum ChessLevel {
  /// Arada rastgele oynar, taşını sık sık açıkta bırakır.
  easy,

  /// İki yarım hamle ileriyi görür.
  medium,

  /// Süre yettiğince derin düşünür.
  hard;

  static ChessLevel byName(Object? name) => values.where((v) => v.name == name).firstOrNull ?? easy;
}

/// Telefondan istenen hamle. Ayrı isolate'e gönderildiği için yalnız düz veri taşır.
@immutable
class ChessEngineRequest {
  const ChessEngineRequest({
    required this.fen,
    required this.level,
    required this.seed,
    this.positionCounts = const {},
    this.timeLimit = const Duration(milliseconds: 1200),
  });

  final String fen;
  final ChessLevel level;

  /// Rastgelelik tohumu: aynı konumda her oyunda aynı hamleyi oynamasın.
  final int seed;

  /// Oyunda oluşmuş konumlar ([ChessBoard.positionKey] → kaç kez): öndeyken tekrarla berabere kalmasın.
  final Map<String, int> positionCounts;

  /// [ChessLevel.hard]'ın düşünme sınırı.
  final Duration timeLimit;
}

/// Sıradaki tarafın hamlesi (UCI: `e2e4`); hamle yoksa null. `compute` ile çağrılır, bu yüzden üst düzey işlevdir.
String? pickChessMove(ChessEngineRequest r) => _ChessSearch(r).pick()?.uci;

/// Alfa-beta araması. Değerler piyonun yüzde biri; artı değer sıradaki taraf için iyidir.
class _ChessSearch {
  _ChessSearch(this._request) : _board = ChessBoard.fromFen(_request.fen), _random = math.Random(_request.seed);

  final ChessEngineRequest _request;
  final ChessBoard _board;
  final math.Random _random;
  final Stopwatch _clock = Stopwatch()..start();

  static const _infinity = 1000000;
  static const _mate = 100000;
  static const _maxPly = 48;

  int _nodes = 0;
  bool _stopped = false;
  bool _timed = false;

  /// Her derinlikte son kesmeyi yapan sessiz hamle: sıralamada öne alınır.
  final List<int> _killers = List.filled(_maxPly + 1, -1);

  ChessMove? pick() {
    final moves = _board.legalMoves()..shuffle(_random);
    if (moves.length < 2) return moves.firstOrNull;
    switch (_request.level) {
      case ChessLevel.easy:
        // Dört hamleden biri rastgele; ötekiler de kaba bir tahminle.
        if (_random.nextInt(4) == 0) return moves.first;
        return _noisy(moves, depth: 1, noise: 110);
      case ChessLevel.medium:
        return _noisy(moves, depth: 2, noise: 18);
      case ChessLevel.hard:
        return _deepening(moves);
    }
  }

  /// Sabit derinlik; her hamlenin değerine rastgele pay eklenir (kesmesiz: değerler karşılaştırılabilir kalsın).
  ChessMove _noisy(List<ChessMove> moves, {required int depth, required int noise}) {
    var best = moves.first, bestScore = -_infinity;
    for (final m in moves) {
      final score = _rootScore(m, depth, -_infinity, _infinity) + _random.nextInt(noise * 2 + 1) - noise;
      if (score > bestScore) {
        best = m;
        bestScore = score;
      }
    }
    return best;
  }

  /// Derinliği birer birer artırır; süre dolunca son tamamlanan derinliğin hamlesi kalır.
  ChessMove _deepening(List<ChessMove> moves) {
    var best = moves.first;
    for (var depth = 1; depth <= 12; depth++) {
      // İlk derinlik süreye bakmadan biter: her zaman düşünülmüş bir hamle olur.
      _timed = depth > 1;
      var alpha = -_infinity;
      ChessMove? current;
      for (final m in moves) {
        final score = _rootScore(m, depth, alpha, _infinity);
        if (_stopped) return best;
        if (score > alpha) {
          alpha = score;
          current = m;
        }
      }
      best = current ?? best;
      // Sıradaki derinlik en iyi hamleden başlar: kesmeler artar.
      moves
        ..remove(best)
        ..insert(0, best);
      if (alpha.abs() > _mate - _maxPly) return best;
    }
    return best;
  }

  int _rootScore(ChessMove m, int depth, int alpha, int beta) {
    _board.make(m);
    final repeated = (_request.positionCounts[_board.positionKey] ?? 0) >= 2;
    final score = repeated ? 0 : -_search(depth - 1, -beta, -alpha, 1);
    _board.unmake(m);
    return score;
  }

  int _search(int depth, int alphaIn, int beta, int ply) {
    if (_timed && (++_nodes & 511) == 0 && _clock.elapsed >= _request.timeLimit) _stopped = true;
    if (_stopped) return 0;
    if (_board.halfmove >= 100) return 0;
    final inCheck = _board.inCheck;
    // Şah altındayken bir adım daha bakılır: mat ile basit şah ayrılsın.
    final left = inCheck ? depth + 1 : depth;
    if (left <= 0 || ply >= _maxPly) return _quiet(alphaIn, beta);
    var alpha = alphaIn;
    var played = false;
    final moves = _board.pseudoMoves();
    final scores = _order(moves, ply);
    for (var i = 0; i < moves.length; i++) {
      final m = _next(moves, scores, i);
      final white = _board.whiteToMove;
      final quiet = _board[m.to] == 0 && m.promotionCode == 0;
      _board.make(m);
      if (_board.isAttacked(_board.kingOf(white: white), byWhite: !white)) {
        _board.unmake(m);
        continue;
      }
      played = true;
      final score = -_search(left - 1, -beta, -alpha, ply + 1);
      _board.unmake(m);
      if (_stopped) return 0;
      if (score >= beta) {
        if (quiet) _killers[ply] = m._raw;
        return beta;
      }
      if (score > alpha) alpha = score;
    }
    // Yakın mat uzak mattan iyidir.
    if (!played) return inCheck ? ply - _mate : 0;
    return alpha;
  }

  /// Alışlar bitene kadar sürer: değiş tokuşun ortasında değer biçilmesin.
  int _quiet(int alphaIn, int beta) {
    final stand = _evaluate();
    if (stand >= beta) return beta;
    var alpha = math.max(alphaIn, stand);
    final moves = _board.pseudoMoves(capturesOnly: true);
    final scores = _order(moves, _maxPly);
    for (var i = 0; i < moves.length; i++) {
      final m = _next(moves, scores, i);
      final white = _board.whiteToMove;
      _board.make(m);
      if (_board.isAttacked(_board.kingOf(white: white), byWhite: !white)) {
        _board.unmake(m);
        continue;
      }
      final score = -_quiet(-beta, -alpha);
      _board.unmake(m);
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
    }
    return alpha;
  }

  /// Değerli taşı ucuz taşla alan hamle önce, sonra terfi, sonra kesme yapan sessiz hamle.
  List<int> _order(List<ChessMove> moves, int ply) => [
    for (final m in moves)
      switch (_board[m.to]) {
        0 => m.promotionCode != 0 ? 700 + m.promotionCode : (m._raw == _killers[ply] ? 600 : 0),
        final taken => 1000 + _value[taken.abs()] * 10 - _value[_board[m.from].abs()] + m.promotionCode,
      },
  ];

  static ChessMove _next(List<ChessMove> moves, List<int> scores, int i) {
    var top = i;
    for (var j = i + 1; j < moves.length; j++) {
      if (scores[j] > scores[top]) top = j;
    }
    if (top != i) {
      final m = moves[i], s = scores[i];
      moves[i] = moves[top];
      scores[i] = scores[top];
      moves[top] = m;
      scores[top] = s;
    }
    return moves[i];
  }

  // ── Konumun değeri ────────────────────────────────────────────────────────────────────────────────────────────

  /// Taş değerleri, [ChessPiece.code] sırasıyla.
  static const _value = [0, 100, 320, 330, 500, 900, 0];

  /// Oyun evresi: ağır ve hafif taşların toplam ağırlığı (başta 24, oyunsonunda 0'a yaklaşır).
  static const _phase = [0, 0, 1, 1, 2, 4, 0];

  /// Taşın duruşunun değeri, beyazın gözünden: [taş kodu][kare], orta oyun ve oyunsonu.
  static final List<List<int>> _middle = _table(
    (piece, ring, fc, r) => switch (piece) {
      1 =>
        const [0, 0, 4, 10, 20, 40, 80, 0][r] +
            (fc == 1
                ? (r == 1
                      ? -12
                      : r < 5
                      ? 14
                      : 0)
                : (fc == 3 && r > 1 && r < 5 ? 5 : 0)),
      2 => const [18, 10, -5, -30][ring] - (r == 0 ? 6 : 0),
      3 => const [12, 9, 4, -8][ring] - (r == 0 ? 8 : 0),
      4 => r == 6 ? 18 : (r == 0 && fc <= 3 ? 6 : 0),
      5 => const [5, 4, 0, -6][ring],
      // Şah köşede, piyonların arkasında.
      6 => r == 0 ? const [-8, 0, 28, 18][(fc - 1) >> 1] : -14 - 10 * r,
      _ => 0,
    },
  );
  static final List<List<int>> _end = _table(
    (piece, ring, fc, r) => switch (piece) {
      1 => const [0, 0, 6, 16, 34, 66, 115, 0][r],
      6 => const [26, 12, -4, -24][ring],
      2 => const [18, 10, -5, -30][ring],
      3 => const [12, 9, 4, -8][ring],
      4 => r == 6 ? 12 : 0,
      5 => const [12, 7, 0, -10][ring],
      _ => 0,
    },
  );

  /// [ring]: merkeze uzaklık halkası (0 merkez, 3 kenar); [fc]: sütunun ortaya uzaklığı (1, 3, 5, 7); [r]: sıra.
  static List<List<int>> _table(int Function(int piece, int ring, int fc, int r) f) => List.generate(7, (piece) {
    return List.generate(64, (s) {
      final fc = (2 * ChessBoard.fileOf(s) - 7).abs(), rc = (2 * ChessBoard.rankOf(s) - 7).abs();
      return f(piece, (math.max(fc, rc) - 1) >> 1, fc, ChessBoard.rankOf(s));
    });
  });

  int _evaluate() {
    var middle = 0, end = 0, phase = 0, white = 0, black = 0, whiteBishops = 0, blackBishops = 0;
    for (var s = 0; s < 64; s++) {
      final c = _board[s];
      if (c == 0) continue;
      final piece = c.abs();
      // Siyahın karesi tahtanın öbür yanından bakılarak okunur.
      final at = c > 0 ? s : s ^ 56;
      phase += _phase[piece];
      if (c > 0) {
        white += _value[piece];
        middle += _middle[piece][at];
        end += _end[piece][at];
        if (piece == 3) whiteBishops++;
      } else {
        black += _value[piece];
        middle -= _middle[piece][at];
        end -= _end[piece][at];
        if (piece == 3) blackBishops++;
      }
    }
    phase = math.min(phase, 24);
    var score = white - black + (middle * phase + end * (24 - phase)) ~/ 24;
    if (whiteBishops > 1) score += 30;
    if (blackBishops > 1) score -= 30;
    // Yalnız şahı kalanı kenara sürer, kendi şahını yaklaştırır: vezir ya da kaleyle mat edebilsin.
    if (black == 0 && white >= 500) score += _drive(_board.kingOf(white: false));
    if (white == 0 && black >= 500) score -= _drive(_board.kingOf(white: true));
    return _board.whiteToMove ? score : -score;
  }

  int _drive(int lone) {
    final a = _board.kingOf(white: true), b = _board.kingOf(white: false);
    final gap =
        (ChessBoard.fileOf(a) - ChessBoard.fileOf(b)).abs() + (ChessBoard.rankOf(a) - ChessBoard.rankOf(b)).abs();
    final edge = (2 * ChessBoard.fileOf(lone) - 7).abs() + (2 * ChessBoard.rankOf(lone) - 7).abs();
    return 10 * edge + 6 * (14 - gap);
  }
}

extension on ChessMove {
  /// Karşılaştırma için hamlenin tam sayısı.
  int get _raw => from | (to << 6) | (promotionCode << 12);
}
