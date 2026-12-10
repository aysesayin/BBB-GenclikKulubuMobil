import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/l10n.dart';

/// Canlıda karşılığı olmayan değerin (lig sezon sayacı, rozet sayısı, pazar bakiyesi) başlıktaki yerinde, o çiple aynı
/// ölçüde mor "Yakında" çipi. Sayı ya da sahte değer göstermez.
class BuanSoonChip extends StatelessWidget {
  const BuanSoonChip({
    super.key,
    required this.semanticLabel,
    this.leading,
    this.height = 34,
    this.fontSize = 13,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
  });

  final String semanticLabel;

  /// Değerin ikonu (sayaçta saat, bakiyede jeton).
  final Widget? leading;
  final double height, fontSize;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        height: height,
        padding: padding,
        decoration: BoxDecoration(color: p.purS, borderRadius: BorderRadius.circular(height / 2)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading case final w?) ...[w, const SizedBox(width: 6)],
            Text(
              context.l10n.commonComingSoon,
              maxLines: 1,
              softWrap: false,
              style: AppTypography.number(fontSize, color: p.purT),
            ),
          ],
        ),
      ),
    );
  }
}
