import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/merge_board.dart';

/// Dört yönün düğmesi: kaydırmanın dokunarak yapılan karşılığı (WCAG 2.5.7; ekran okuyucu ve tek parmak için). Yönler
/// dile göre çevrilmez.
class MergeControls extends StatelessWidget {
  const MergeControls({super.key, required this.onMove});

  final ValueChanged<MergeDirection> onMove;

  static const _icons = {
    MergeDirection.left: 'M19 12H5M12 19l-7-7 7-7',
    MergeDirection.up: 'M12 19V5M5 12l7-7 7 7',
    MergeDirection.down: 'M12 5v14M19 12l-7 7-7-7',
    MergeDirection.right: 'M5 12h14M12 5l7 7-7 7',
  };

  static String labelOf(AppLocalizations l, MergeDirection d) => switch (d) {
    MergeDirection.up => l.gameMergeUp,
    MergeDirection.down => l.gameMergeDown,
    MergeDirection.left => l.gameMergeLeft,
    MergeDirection.right => l.gameMergeRight,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          for (final MapEntry(key: d, value: icon) in _icons.entries) ...[
            if (d != MergeDirection.left) const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 56,
                child: GameSurface(
                  semanticLabel: labelOf(context.l10n, d),
                  tapHaptic: false,
                  onTap: () => onMove(d),
                  child: Center(child: AppIcon(icon, size: 26, color: p.teal, strokeWidth: 2.6)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
