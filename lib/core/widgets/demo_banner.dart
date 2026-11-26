import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../network/live_features.dart';
import '../theme/app_theme.dart';

/// Canlı modda hâlâ mock'tan beslenen alanlar (BUAN, Fırsatlar, Kartım) için ince üst şerit.
/// Mock/yerel modda ya da alan canlıya bağlıysa hiçbir şey çizmez.
class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key, required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible || !LiveFeatures.showDemoBadge) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 6, 16, 6),
        color: p.warningSoft,
        child: Text(
          l.demoBanner,
          style: AppTypography.body(12, weight: FontWeight.w900, color: p.warningText),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
