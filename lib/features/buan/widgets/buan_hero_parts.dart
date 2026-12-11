import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../l10n/l10n.dart';

/// Hero parçaları (tasarım E · BUAN): üst satır, BU'AN puanı, seviye kartı.
class HeroTopRow extends StatelessWidget {
  const HeroTopRow({super.key, required this.onHistory});

  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(10)),
          alignment: Alignment.center,
          child: SvgArt(
            '<svg viewBox="0 0 24 24"><path d="M7 4.5l13 7.5-13 7.5z" fill="${p.coinMark.hex}" stroke="${p.coinMark.hex}" '
            'stroke-width="2" stroke-linejoin="round"/></svg>',
            width: 20,
            height: 20,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(l.buanHomeTitle, maxLines: 1, style: AppTypography.display(22, color: p.onBuan)),
          ),
        ),
        Semantics(
          button: true,
          label: l.buanHomeHistorySemantics,
          excludeSemantics: true,
          child: Material(
            color: p.paper.withValues(alpha: .16),
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: onHistory,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                child: Text(l.buanHomeHistory, style: AppTypography.body(13, weight: FontWeight.w900, color: p.paper)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Büyük BU'AN puanı: halka coin + count-up sayı. [balance] null → sayının yerinde iskelet çubuğu.
class HeroBalance extends StatelessWidget {
  const HeroBalance({super.key, required this.balance});

  final int? balance;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final amount = balance;
    final coin = SvgArt(
      '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="11" fill="${p.paper.hex}"/>'
      '<circle cx="12" cy="12" r="9" fill="${p.buanFill.hex}"/><path d="M9.8 8l6.4 4-6.4 4z" fill="${p.glow.hex}"/></svg>',
      width: 44,
      height: 44,
    );
    return Semantics(
      liveRegion: true,
      label: amount == null ? null : context.l10n.buanBalanceSemantics(Fmt.number(amount)),
      excludeSemantics: true,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            coin,
            const SizedBox(width: 10),
            if (amount == null)
              Container(
                width: 150,
                height: 40,
                decoration: BoxDecoration(color: p.paper.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)),
              )
            else
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: CountUpText(value: amount, style: AppTypography.number(52, height: 1.05, color: p.onBuan)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Seviye kartı: "Sv 3 · Kâşif" çipi + "Efsane seviyesine 7.550", ilerleme çubuğu, seviye adları.
/// [HeroLevelCard.comingSoon]: canlıda seviye ucu yokken aynı kart; çipte "Seviye · Yakında", çubuk boş.
class HeroLevelCard extends StatelessWidget {
  const HeroLevelCard({super.key, required BuanLevel this.level});

  const HeroLevelCard.comingSoon({super.key}) : level = null;

  /// null → "Yakında".
  final BuanLevel? level;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final soft = p.onBuan.withValues(alpha: .9);
    final lv = level;
    final next = lv?.nextName;
    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: p.paper.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: p.cta, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  lv == null ? l.buanLevelSoon : l.buanLevelChip(lv.level, lv.name),
                  maxLines: 1,
                  softWrap: false,
                  style: AppTypography.body(13, weight: FontWeight.w900, color: p.onCta),
                ),
              ),
              const Spacer(),
              if (lv != null && next != null)
                Flexible(
                  flex: 3,
                  child: Text(
                    l.buanLevelToNext(next, Fmt.number(lv.pointsToNext)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: AppTypography.number(13, color: soft),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            label: l.buanLevelProgress,
            child: AppProgressBar(
              value: lv?.progress ?? 0,
              height: 10,
              track: p.paper.withValues(alpha: .2),
              gradient: LinearGradient(colors: [p.secondary, p.glow]),
            ),
          ),
          if (lv != null && lv.tiers.isNotEmpty) ...[
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final t in lv.tiers)
                    Flexible(
                      child: Text(
                        t,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: AppTypography.body(10, weight: FontWeight.w900, color: p.onBuan.withValues(alpha: .85)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    if (lv != null) return card;
    return Semantics(label: l.buanLevelSoonSemantics, excludeSemantics: true, child: card);
  }
}
