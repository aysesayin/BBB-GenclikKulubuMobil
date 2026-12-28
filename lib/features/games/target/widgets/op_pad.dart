import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/target_puzzle.dart';
import 'number_grid.dart' show SelectedBadge;
import 'target_icons.dart';

/// Dört işlem düğmesi (60 px). Sayı seçilmeden pasif (sönük); seçili işlem turkuaz çerçeve + onay rozeti.
class OpPad extends StatelessWidget {
  const OpPad({super.key, required this.selected, required this.enabled, required this.onTap});

  final TargetOp? selected;
  final bool enabled;
  final ValueChanged<TargetOp> onTap;

  static const height = 60.0;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.l10n.gameTargetOps,
    explicitChildNodes: true,
    child: Row(
      children: [
        for (final (i, op) in TargetOp.values.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _OpButton(op: op, selected: op == selected, enabled: enabled, onTap: () => onTap(op)),
          ),
        ],
      ],
    ),
  );
}

class _OpButton extends StatelessWidget {
  const _OpButton({required this.op, required this.selected, required this.enabled, required this.onTap});

  final TargetOp op;
  final bool selected, enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final name = targetOpName(context.l10n, op);
    final icon = TargetIcons.of(op);
    if (!enabled) {
      return Semantics(
        button: true,
        enabled: false,
        label: name,
        child: ExcludeSemantics(
          child: GameSurface(
            tone: GameSurfaceTone.muted,
            radius: 16,
            child: SizedBox(
              height: OpPad.height,
              child: Center(child: AppIcon(icon, size: 26, color: p.mut, strokeWidth: 2.6)),
            ),
          ),
        ),
      );
    }
    return GameSurface(
      selected: selected,
      radius: 16,
      semanticLabel: name,
      onTap: onTap,
      child: SizedBox(
        height: OpPad.height,
        child: Stack(
          children: [
            Center(child: AppIcon(icon, size: 28, color: selected ? p.teal : p.ink, strokeWidth: 2.8)),
            if (selected) const PositionedDirectional(top: 6, end: 6, child: SelectedBadge()),
          ],
        ),
      ),
    );
  }
}
