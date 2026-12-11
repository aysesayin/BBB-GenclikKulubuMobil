import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// C3 alt kartı: "Kasada kullanınca hesabına geçer  +100". Aşağıdan kayarak gelir (hareket azaltmada sabit).
/// Yalnız ödüllü fırsatta (canlı `buanKazanim`); ödülsüzde çizilmez.
class ClaimRewardCard extends StatelessWidget {
  const ClaimRewardCard({super.key, required this.reward});

  final int reward;

  static const _slide = Duration(milliseconds: 375);

  @override
  Widget build(BuildContext context) {
    if (reward <= 0) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final card = Semantics(
      liveRegion: true,
      label: l.oppClaimRewardSemantics(Fmt.signed(reward)),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            const BuanCoin(size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l.oppClaimRewardNote,
                style: AppTypography.body(14, weight: FontWeight.w800, color: p.onChip, height: 1.3),
              ),
            ),
            const SizedBox(width: 12),
            Text(Fmt.signed(reward), softWrap: false, style: AppTypography.number(18, color: p.glow)),
          ],
        ),
      ),
    );
    final framed = Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 6), child: card);
    if (context.reduceMotion) return framed;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: _slide,
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 40 * (1 - t)), child: child),
      ),
      child: framed,
    );
  }
}
