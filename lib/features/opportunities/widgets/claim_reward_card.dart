import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// C3 alt kartı: "Kasada kullanınca hesabına geçer  +100". Aşağıdan kayarak gelir (hareket azaltmada sabit).
/// Canlıda ödül alanı yok: tutarın yerinde küçük "Yakında" hapı; mağaza derlemesinde ve mock'ta ödülsüz fırsatta çizilmez.
class ClaimRewardCard extends StatelessWidget {
  const ClaimRewardCard({super.key, required this.reward, this.live});

  final int reward;

  /// Test için; verilmezse [ApiConfig.isLive].
  final bool? live;

  static const _slide = Duration(milliseconds: 375);

  @override
  Widget build(BuildContext context) {
    final soon = reward <= 0;
    if (soon && !((live ?? ApiConfig.isLive) && ApiConfig.showComingSoon)) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final card = Semantics(
      liveRegion: true,
      label: soon ? l.oppRewardSoonSemantics : l.oppClaimRewardSemantics(Fmt.signed(reward)),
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
            // TODO(varsayım): tasarımda "Yakında" hapı yok; BuanSoonChip renkleriyle tutarın yerinde küçük hap.
            if (soon)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: p.purS, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  l.commonComingSoon,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTypography.number(12, color: p.purT),
                ),
              )
            else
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
