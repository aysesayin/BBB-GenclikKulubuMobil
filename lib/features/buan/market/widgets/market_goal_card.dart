import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/gift_goal_store.dart';
import 'gift_look.dart';

/// Pazarın üstündeki mor "Hedefin" kartı (A tasarımı): hediye, bakiyeye göre ilerleme, kalan puan ve son 7 günün
/// hızıyla tahmini gün; altta bakiye yetmiyorsa "Puan kazan", yetiyorsa "Hediyeyi al".
class MarketGoalCard extends StatelessWidget {
  const MarketGoalCard({
    super.key,
    required this.reward,
    required this.balance,
    required this.daysToGoal,
    required this.onOpen,
    required this.onChange,
    required this.onEarn,
  });

  final BuanReward reward;
  final int balance;

  /// "Bu hızla yaklaşık N gün"; null → satır yazılmaz.
  final int? daysToGoal;

  /// Hediye sayfası (kart ve "Hediyeyi al").
  final VoidCallback onOpen;

  /// Hedef seçici; null → "Değiştir" yok (tek hediye).
  final VoidCallback? onChange;
  final VoidCallback onEarn;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fg = p.onBuan;
    final ready = reward.price <= balance;
    final percent = GiftGoalStore.percent(balance, reward.price);
    final left = reward.price - balance;
    final days = daysToGoal;
    final remaining = reward.remaining;
    final meta = [
      if (reward.delivery case final d?) giftDeliveryLabel(l, d),
      if (remaining != null) l.buanMarketStockCount(remaining),
    ].join(' · ');
    final note = ready ? l.buanGoalReady : [l.buanGoalLeft(Fmt.number(left)), if (days != null) l.buanGoalDays(days)].join(' · ');
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.buanFill,
          borderRadius: BorderRadius.circular(AppRadii.card),
          boxShadow: [BoxShadow(color: p.buanShadow, offset: const Offset(0, 6))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Semantics(
                  header: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: fg.withValues(alpha: .16), borderRadius: BorderRadius.circular(AppRadii.pill)),
                    child: Text(
                      context.upper(l.buanGoalLabel),
                      style: AppTypography.body(12, weight: FontWeight.w900, color: fg).copyWith(letterSpacing: .6),
                    ),
                  ),
                ),
                const Spacer(),
                if (onChange case final change?)
                  Pressable(
                    onTap: change,
                    semanticLabel: l.buanGoalChangeSemantics,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            l.buanGoalChange,
                            style: AppTypography.body(14, weight: FontWeight.w800, color: fg).copyWith(
                              decoration: TextDecoration.underline,
                              decorationColor: fg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Pressable(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(AppRadii.md),
              semanticLabel: [reward.title, if (meta.isNotEmpty) meta].join(', '),
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox(width: 64, height: 64, child: GiftArt(reward: reward, iconSize: 36)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reward.title,
                            style: AppTypography.body(17, weight: FontWeight.w900, height: 1.2, color: fg),
                          ),
                          if (meta.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(meta, style: AppTypography.body(13, weight: FontWeight.w700, color: fg)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    value: l.a11yBuanTaskProgress(percent),
                    child: GiftProgressBar(value: percent / 100, track: fg.withValues(alpha: .22), fill: p.cta, height: 12),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.buanGoalProgress(Fmt.number(balance), Fmt.number(reward.price)),
                          style: AppTypography.number(14, weight: FontWeight.w900, color: fg),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExcludeSemantics(
                        child: Text(l.buanGoalPercent(percent), style: AppTypography.number(14, weight: FontWeight.w900, color: fg)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(note, style: AppTypography.body(13, weight: FontWeight.w700, color: fg)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppButton(
              label: ready ? l.buanGoalGet : l.buanGoalEarn,
              icon: ready ? AppIcons.gift : AppIcons.sparkle,
              onPressed: ready ? onOpen : onEarn,
            ),
          ],
        ),
      ),
    );
  }
}

/// Hedef seçici (alttan): hedef olabilecek hediyeler, ucuzdan pahalıya; seçilenin kimliği, vazgeçilirse null.
Future<String?> pickGiftGoal(BuildContext context, List<BuanReward> choices, String? selected) => AppSheet.show<String>(
  context,
  builder: (ctx) {
    final p = ctx.palette;
    final l = ctx.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.buanGoalPickTitle, style: AppTypography.display(24, color: p.ink)),
        ),
        const SizedBox(height: 8),
        for (final r in choices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 64,
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(width: 48, height: 48, child: GiftArt(reward: r, iconSize: 28, photo: false)),
            ),
            title: Text(
              r.title,
              style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
            ),
            subtitle: Text(
              l.buanAmount(Fmt.number(r.price)),
              style: AppTypography.number(13, weight: FontWeight.w800, color: p.purT),
            ),
            trailing: r.id == selected ? AppIcon(AppIcons.check, size: 20, color: p.teal, strokeWidth: 2.6) : null,
            selected: r.id == selected,
            onTap: () {
              Haptics.selection();
              Navigator.of(ctx).pop(r.id);
            },
          ),
      ],
    );
  },
);
