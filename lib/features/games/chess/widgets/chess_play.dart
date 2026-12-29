import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../target/widgets/target_icons.dart';
import '../../widgets/frame/frame.dart';
import '../data/chess_board.dart';
import '../view_model/chess_view_model.dart';
import 'chess_board_view.dart';
import 'chess_icons.dart';
import 'chess_piece_art.dart';
import 'chess_player_strip.dart';

/// Oyun: üstte tahtanın üst yanındaki oyuncu, tahta, altta öteki oyuncu ve düğmeler.
class ChessPlay extends StatelessWidget {
  const ChessPlay({super.key, required this.vm, required this.onTap, required this.onUndo});

  final ChessViewModel vm;
  final ValueChanged<int> onTap;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final undo = AppButton.outline(
      label: l.gameChessUndo,
      icon: TargetIcons.undo,
      onPressed: vm.canUndo ? onUndo : null,
    );
    final flip = AppButton.outline(label: l.gameChessFlip, icon: ChessIcons.flip, onPressed: vm.flip);
    return GameBoardLayout(
      gap: 10,
      top: ChessPlayerStrip(vm: vm, white: vm.flipped),
      board: ChessBoardView(vm: vm, onTap: onTap),
      bottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChessPlayerStrip(vm: vm, white: !vm.flipped),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
              // Düğme adları tek satırda sığmıyorsa alt alta.
              if (c.maxWidth < 320 * scale) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [undo, const SizedBox(height: 10), flip],
                );
              }
              return Row(
                children: [
                  Expanded(flex: 5, child: undo),
                  const SizedBox(width: 10),
                  Expanded(flex: 6, child: flip),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// "Piyonun ne olsun?" sayfası; kapatılırsa null (piyon yerinde kalır).
Future<ChessPiece?> showChessPromotion(BuildContext context, {required bool white}) => AppSheet.show<ChessPiece>(
  context,
  builder: (ctx) {
    final p = ctx.palette;
    final l = ctx.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.gameChessPromote, style: AppTypography.display(24, height: 1.1, color: p.ink)),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (_, c) {
            final perRow = c.maxWidth / 4 < 72 * MediaQuery.textScalerOf(ctx).scale(16) / 16 ? 2 : 4;
            final width = (c.maxWidth - 10 * (perRow - 1)) / perRow;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final piece in const [ChessPiece.queen, ChessPiece.rook, ChessPiece.bishop, ChessPiece.knight])
                  SizedBox(
                    width: width,
                    child: GameSurface(
                      semanticLabel: l.gameChessPiece(piece.name),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                      onTap: () => Navigator.of(ctx).pop(piece),
                      child: Column(
                        children: [
                          ChessPieceArt(code: white ? piece.code : -piece.code, size: 52),
                          const SizedBox(height: 4),
                          Text(
                            l.gameChessPiece(piece.name),
                            textAlign: TextAlign.center,
                            style: AppTypography.body(14, weight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  },
);
