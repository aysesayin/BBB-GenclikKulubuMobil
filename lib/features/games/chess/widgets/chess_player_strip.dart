import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/chess_board.dart';
import '../view_model/chess_view_model.dart';
import 'chess_piece_art.dart';
import 'chess_texts.dart';

/// Bir oyuncunun şeridi: rengi, adı, durumu (sıra / düşünüyor / şah; hamlesini yaptıysa son hamlesi), aldığı taşlar ve
/// taşça öndeyse farkı. Sırası gelen şerit turkuaz çerçevelidir. Ekran okuyucu tek cümlede okur.
class ChessPlayerStrip extends StatelessWidget {
  const ChessPlayerStrip({super.key, required this.vm, required this.white});

  final ChessViewModel vm;
  final bool white;

  /// Taşların alışılmış değerleri (piyon, at, fil, kale, vezir, şah).
  static const _values = [1, 3, 3, 5, 9, 0];

  static int _worth(List<int> codes) => codes.fold(0, (sum, c) => sum + _values[c.abs() - 1]);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final game = vm.game;
    final toMove = game.outcome == null && game.whiteToMove == white;
    final phone = vm.mode == ChessMode.phone && white != vm.humanWhite;
    final last = game.lastMove;
    final (status, alert) = switch (toMove) {
      true when game.inCheck => (l.gameChessCheck, true),
      true when phone => (l.gameChessThinking, false),
      true => (l.gameChessTurn, false),
      false when last != null && game.whiteToMove != white => (l.gameChessLastMove(ChessTexts.move(last)), false),
      _ => (null, false),
    };
    final name = vm.mode == ChessMode.twoPlayers
        ? (white ? l.gameChessWhite : l.gameChessBlack)
        : (phone ? l.gameChessPhoneName(ChessTexts.level(l, vm.level)) : l.gameChessYou);
    final taken = game.capturedBy(white: white)..sort((a, b) => b.abs().compareTo(a.abs()));
    final ahead = _materialOf(white) - _materialOf(!white);

    return Semantics(
      container: true,
      label: [
        name,
        if (vm.mode == ChessMode.phone) white ? l.gameChessWhite : l.gameChessBlack,
        ?status,
        if (taken.isNotEmpty) l.gameChessTakenList(taken.map((c) => ChessTexts.piece(l, c)).join(', ')),
        if (ahead > 0) l.gameChessAhead(ahead),
      ].join(', '),
      excludeSemantics: true,
      child: GameSurface(
        borderColor: toMove ? (alert ? p.error : p.teal) : null,
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
        child: Row(
          children: [
            ChessPieceChip(codes: [white ? ChessPiece.king.code : -ChessPiece.king.code], size: 32, padding: 3),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        name,
                        style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                      ),
                      if (status != null)
                        Text(
                          status,
                          style: AppTypography.body(
                            13,
                            weight: toMove ? FontWeight.w800 : FontWeight.w600,
                            color: alert ? p.errorText : (toMove ? p.teal : p.mut),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  // Yeri hep durur: taş alınınca tahta aşağı kaymaz.
                  SizedBox(
                    height: 24,
                    child: Row(
                      children: [
                        // Çok taş varsa küçülür.
                        if (taken.isNotEmpty)
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: ChessPieceChip(codes: taken, size: 20),
                            ),
                          ),
                        if (ahead > 0) ...[
                          if (taken.isNotEmpty) const SizedBox(width: 6),
                          Text(
                            '+$ahead',
                            textDirection: TextDirection.ltr,
                            textScaler: TextScaler.noScaling,
                            style: AppTypography.number(14, color: p.mut, height: 1),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tahtadaki taşların toplam değeri (terfi de sayılır).
  int _materialOf(bool white) => _worth([
    for (var s = 0; s < 64; s++)
      if (vm.game.board[s] case final c when c != 0 && (c > 0) == white) c,
  ]);
}
