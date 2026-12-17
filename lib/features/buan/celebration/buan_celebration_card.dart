import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_celebration.dart';
import '../../../l10n/l10n.dart';

/// Kazanım kutlaması kartı: konfeti, "+85 BU'AN", olay satırları (puan, seri, seviye, rozet, lig) ve seri notu.
class BuanCelebrationCard extends StatelessWidget {
  const BuanCelebrationCard({super.key, required this.data, required this.onDone});

  final BuanCelebration data;
  final VoidCallback onDone;

  /// Kök navigatörde tam ekran karartma + ortada kart; kapanınca döner.
  static Future<void> show(BuildContext context, BuanCelebration data) => showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: context.palette.night.withValues(alpha: .6),
    pageBuilder: (ctx, _, _) => Stack(
      children: [
        const Positioned.fill(child: IgnorePointer(child: CelebrationOverlay(play: true))),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            // Pencere adıyla okunur, içerik ayrı bölüm (WCAG 4.1.2).
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: ctx.l10n.buanCelebrateTitle,
              child: BuanCelebrationCard(data: data, onDone: () => Navigator.of(ctx).pop()),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final streak = data.streak;
    return Material(
      color: p.sf,
      borderRadius: BorderRadius.circular(AppRadii.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l.buanCelebrateTitle,
                  textAlign: TextAlign.center,
                  style: AppTypography.display(26, color: p.ink),
                ),
              ),
              if (data.total > 0) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  label: l.buanAmount(Fmt.signed(data.total)),
                  excludeSemantics: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BuanCoin(size: 40),
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(l.buanAmount(Fmt.signed(data.total)), maxLines: 1, style: AppTypography.number(40, color: p.purT)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final item in data.items)
                        if (item.type != BuanCelebrationType.unknown) _Row(item: item),
                    ],
                  ),
                ),
              ),
              if (streak != null) ...[
                const SizedBox(height: 8),
                Text(
                  switch (streak.target) {
                    final target? => l.buanCelebrateStreakOf(streak.days, target),
                    null => l.buanCelebrateStreakDay(streak.days),
                  },
                  textAlign: TextAlign.center,
                  style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut),
                ),
              ],
              const SizedBox(height: 16),
              AppButton(label: l.buanCelebrateDone, onPressed: onDone),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item});

  final BuanCelebrationItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (icon, text) = switch (item.type) {
      BuanCelebrationType.points => (AppIcons.sparkle, l.buanCelebratePoints(item.title)),
      BuanCelebrationType.streak => (AppIcons.flame, l.buanCelebrateStreakItem(item.streakDays ?? 0)),
      BuanCelebrationType.level => (AppIcons.trophy, l.buanCelebrateLevelItem(item.title)),
      BuanCelebrationType.badge => (AppIcons.gift, l.buanCelebrateBadgeItem(item.title)),
      BuanCelebrationType.league => (AppIcons.trophy, l.buanCelebrateLeagueItem(item.title)),
      BuanCelebrationType.unknown => (AppIcons.sparkle, item.title),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: p.purS, borderRadius: BorderRadius.circular(12)),
            alignment: Alignment.center,
            child: AppIcon(icon, size: 20, color: p.purT),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
            ),
          ),
          if (item.amount > 0) ...[
            const SizedBox(width: 8),
            Text(Fmt.signed(item.amount), softWrap: false, style: AppTypography.number(16, color: p.purT)),
          ],
        ],
      ),
    );
  }
}
