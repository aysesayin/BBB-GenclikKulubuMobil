import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../l10n/l10n.dart';

/// Hero parçaları (tasarım E · BUAN): üst satır, BU'AN puanı, seviye kartı.
class HeroTopRow extends StatelessWidget {
  const HeroTopRow({super.key, required this.onHistory});

  /// null → "Geçmiş" çipi çizilmez (misafir).
  final VoidCallback? onHistory;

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
            '<svg viewBox="0 0 24 24"><path d="M17 4.5l-13 7.5 13 7.5z" fill="${p.coinMark.hex}" stroke="${p.coinMark.hex}" '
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
        if (onHistory case final onHistory?)
          Pressable(
            onTap: onHistory,
            scale: PressScale.small,
            borderRadius: BorderRadius.circular(20),
            // Mor degrade zeminde yarı saydam çip: örtü açık renkte ki basış görünsün.
            overlayColor: p.paper,
            semanticLabel: l.buanHomeHistorySemantics,
            child: ExcludeSemantics(
              child: DecoratedBox(
                // Koyu temada degrade açık mor: beyaz yazı koyu mor çipte ≥ 4,5:1 (WCAG 1.4.3).
                decoration: BoxDecoration(
                  color: p.isDark ? p.buanShadow : p.paper.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: AppSpacing.minTouch, minWidth: AppSpacing.minTouch),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  child: Text(
                    l.buanHomeHistory,
                    style: AppTypography.body(13, weight: FontWeight.w900, color: p.paper),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Misafir: puanın yerinde giriş çağrısı ("Giriş yap / Üye ol"; girişten sonra BU'AN'a dönülür).
class HeroGuestPrompt extends StatelessWidget {
  const HeroGuestPrompt({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _HeroCoin(),
              const SizedBox(width: 10),
              Expanded(
                child: Text(l.buanGuestTitle, style: AppTypography.display(22, height: 1.1, color: p.onBuan)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AppButton(label: l.onbWelcomeAccount, size: AppButtonSize.medium, onPressed: () => AuthGate.openLogin(context)),
        ],
      ),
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
    const coin = _HeroCoin();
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
                  alignment: AlignmentDirectional.centerStart,
                  child: CountUpText(
                    value: amount,
                    style: AppTypography.number(52, height: 1.05, color: p.onBuan),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Seviye kartı: "Sv 3 · Kâşif" çipi + "Efsane seviyesine 7.550", ilerleme çubuğu, seviye adları (çok seviyede her ad
/// kendi payında solarak kısalır).
class HeroLevelCard extends StatelessWidget {
  const HeroLevelCard({super.key, required this.level});

  final BuanLevel level;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final soft = p.onBuan; // düz renk: saydam beyaz koyu temada 4,5:1'in altına iner (WCAG 1.4.3)
    final lv = level;
    final next = lv.nextName;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      // Koyu temada açık örtü yazıyı soldurur: kart koyu mor örtüyle ayrılır.
      decoration: BoxDecoration(
        color: p.isDark ? p.buanShadow.withValues(alpha: .45) : p.paper.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Seviye adı panelden serbest (15+ seviye, uzun ad): çip satırın en çok yarısını alır ve tek satırda kısalır,
          // kalan yer "sonraki seviyeye" metninin. Kısalan metni ekran okuyucu yine tam okur.
          LayoutBuilder(
            builder: (context, c) {
              final chip = l.buanLevelChip(lv.level, lv.name);
              return Row(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: next == null ? c.maxWidth : c.maxWidth * .5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: p.cta, borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        chip,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(13, weight: FontWeight.w900, color: p.onCta),
                      ),
                    ),
                  ),
                  if (next != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l.buanLevelToNext(next, Fmt.number(lv.pointsToNext)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: AppTypography.number(13, color: soft),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Semantics(
            label: l.buanLevelProgress,
            child: AppProgressBar(
              value: lv.progress,
              height: 10,
              track: p.isDark ? p.buanShadow : p.paper.withValues(alpha: .2),
              gradient: LinearGradient(colors: [p.secondary, p.glow]),
            ),
          ),
          if (lv.tiers.isNotEmpty) ...[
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
                        style: AppTypography.body(11, weight: FontWeight.w900, color: p.onBuan),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Hero'daki halka coin (mor zeminde beyaz çerçeveli): puanın ve misafir çağrısının başında.
class _HeroCoin extends StatelessWidget {
  const _HeroCoin();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SvgArt(
      '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="11" fill="${p.paper.hex}"/>'
      '<circle cx="12" cy="12" r="9" fill="${p.buanFill.hex}"/><path d="M14.2 8l-6.4 4 6.4 4z" fill="${p.glow.hex}"/></svg>',
      width: 44,
      height: 44,
    );
  }
}
