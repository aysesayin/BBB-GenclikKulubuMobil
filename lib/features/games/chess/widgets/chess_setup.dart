import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/chess_board.dart';
import '../data/chess_engine.dart';
import '../view_model/chess_view_model.dart';
import 'chess_icons.dart';
import 'chess_piece_art.dart';
import 'chess_texts.dart';

/// Başlangıç: rakip (telefon / iki kişi), telefona karşı puan hedefi ([reward] > 0 ise), zorluk ve
/// taş rengi. "Başla" alt şerittedir.
class ChessSetup extends StatelessWidget {
  const ChessSetup({super.key, required this.vm, this.reward = 0});

  final ChessViewModel vm;

  /// Bugün kazanılabilecek BU'AN (0 → hedef satırı yok).
  final int reward;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final record = vm.record;
    final phone = vm.mode == ChessMode.phone;
    final king = ChessPiece.king.code;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.gameChessSetupTitle, style: AppTypography.display(28, color: p.ink)),
        ),
        const SizedBox(height: 14),
        _Choices(
          minWidth: 130,
          children: [
            _Choice(
              label: l.gameChessPhone,
              art: AppIcon(ChessIcons.phone, size: 34, color: p.teal, strokeWidth: 2),
              selected: phone,
              onTap: () => vm.selectMode(ChessMode.phone),
            ),
            _Choice(
              label: l.gameChessTwo,
              art: AppIcon(ChessIcons.twoPeople, size: 34, color: p.teal, strokeWidth: 2),
              selected: !phone,
              onTap: () => vm.selectMode(ChessMode.twoPlayers),
            ),
          ],
        ),
        if (phone) ...[
          if (reward > 0) ...[const SizedBox(height: 14), GameGoalLine(goal: l.gameGoalChess, reward: reward)],
          _Heading(l.gameChessLevel),
          _Choices(
            children: [
              for (final v in ChessLevel.values)
                _Choice(
                  label: ChessTexts.level(l, v),
                  group: l.gameChessLevel,
                  selected: vm.level == v,
                  onTap: () => vm.selectLevel(v),
                ),
            ],
          ),
          _Heading(l.gameChessSide),
          _Choices(
            children: [
              for (final v in ChessSide.values)
                _Choice(
                  label: ChessTexts.side(l, v),
                  group: l.gameChessSide,
                  art: switch (v) {
                    ChessSide.white => ChessPieceChip(codes: [king], size: 34, padding: 4),
                    ChessSide.black => ChessPieceChip(codes: [-king], size: 34, padding: 4),
                    ChessSide.random => ChessPieceChip(codes: [king, -king], size: 34, padding: 4),
                  },
                  selected: vm.side == v,
                  onTap: () => vm.selectSide(v),
                ),
            ],
          ),
          if (record != null && record.plays > 0) ...[
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: AppIcon(AppIcons.trophy, size: 20, color: p.accentText)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.gameChessRecord(record.best, record.plays),
                    style: AppTypography.body(14, color: p.mut, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
        ] else ...[
          const SizedBox(height: 16),
          Text(l.gameChessTwoBody, style: AppTypography.body(15, color: p.ink, height: 1.4)),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTypography.body(16, weight: FontWeight.w900, color: context.palette.ink),
      ),
    ),
  );
}

/// Yan yana seçenekler; dar ekranda ya da büyük yazıda alt alta.
class _Choices extends StatelessWidget {
  const _Choices({required this.children, this.minWidth = 92});

  final List<Widget> children;

  /// Seçeneğin olağan yazı boyunda gereken en az genişliği.
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final width = (c.maxWidth - 10 * (children.length - 1)) / children.length;
      if (width < minWidth * scale) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, child) in children.indexed) ...[if (i > 0) const SizedBox(height: 10), child],
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: child),
            ],
          ],
        ),
      );
    },
  );
}

/// Tek seçenek (radyo düğmesi gibi okunur): seçilince turkuaz çerçeve ve onay işareti.
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap, this.group, this.art});

  final String label;

  /// Ekran okuyucuda adın önüne gelen grup ("Zorluk, Orta").
  final String? group;
  final Widget? art;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () {
        GameFeedback.select();
        onTap();
      },
      borderRadius: BorderRadius.circular(14),
      checked: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: [?group, label].join(', '),
      child: ExcludeSemantics(
        child: GameSurface(
          tone: selected ? GameSurfaceTone.selected : GameSurfaceTone.plain,
          borderColor: selected ? null : p.borderStrong,
          mark: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (art case final art?) ...[art, const SizedBox(height: 6)],
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
