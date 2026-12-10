import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../l10n/l10n.dart';
import '../../buan/widgets/buan_soon_chip.dart';

/// Canlıda karşılığı olmayan kategori süzgeci: tasarımdaki çiple aynı ölçü, etiketin yanında "Yakında".
class SoonFilterPill extends StatelessWidget {
  const SoonFilterPill({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final soon = context.l10n.commonComingSoon;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $soon',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          Haptics.light();
          onTap();
        },
        child: AnimatedContainer(
          duration: AppDurations.chip,
          height: 40,
          padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
          decoration: BoxDecoration(
            color: selected ? p.ink : p.sf,
            borderRadius: BorderRadius.circular(20),
            border: selected ? null : Border.all(color: p.line, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, maxLines: 1, style: AppTypography.body(14, weight: FontWeight.w900, color: selected ? p.bg : p.ink)),
              const SizedBox(width: 6),
              BuanSoonChip(semanticLabel: soon, height: 22, fontSize: 11, padding: const EdgeInsets.symmetric(horizontal: 8)),
            ],
          ),
        ),
      ),
    );
  }
}
