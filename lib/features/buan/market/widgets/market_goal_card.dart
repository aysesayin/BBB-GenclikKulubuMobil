import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/gift_goal_store.dart';
import 'gift_look.dart';
import 'market_tones.dart';

/// Pazarın bakiye bandına binen "Hedefin" kartı (M2 tasarımı, 29 Ara 2026): çizim, hediyenin adı ve kalan puan; sağda
/// yüzde halkası. Karta dokununca hediye sayfası açılır (bakiye yetiyorsa orada alınır; "bu hızla yaklaşık N gün" orada);
/// birden çok hediye varsa altta "Hedefini değiştir".
class MarketGoalCard extends StatelessWidget {
  const MarketGoalCard({
    super.key,
    required this.reward,
    required this.balance,
    required this.onOpen,
    required this.onChange,
  });

  final BuanReward reward;
  final int balance;

  /// Hediye sayfası.
  final VoidCallback onOpen;

  /// Hedef seçici; null → "Hedefini değiştir" yok (tek hediye).
  final VoidCallback? onChange;

  static const _radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final ready = reward.price <= balance;
    final percent = GiftGoalStore.percent(balance, reward.price);
    final note = ready ? l.buanGoalReady : l.buanGoalLeft(Fmt.number(reward.price - balance));
    final accent = marketAccent(p);
    final change = onChange;
    const top = BorderRadius.vertical(top: Radius.circular(_radius));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(_radius),
        boxShadow: [BoxShadow(color: p.night.withValues(alpha: p.isDark ? .4 : .12), blurRadius: 28, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            onTap: onOpen,
            borderRadius: change == null ? BorderRadius.circular(_radius) : top,
            semanticLabel: '${l.buanGoalLabel}: ${reward.title}. $note. ${l.a11yBuanTaskProgress(percent)}',
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(width: 72, height: 72, child: GiftArt(reward: reward, iconSize: 38)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.buanGoalLabel, style: AppTypography.body(12, weight: FontWeight.w900, color: accent)),
                          const SizedBox(height: 2),
                          Text(reward.title, style: AppTypography.body(15, weight: FontWeight.w900, height: 1.25, color: p.ink)),
                          const SizedBox(height: 2),
                          Text(note, style: AppTypography.body(13, weight: FontWeight.w700, color: ready ? p.grnT : p.mut)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    GoalRing(percent: percent, color: ready ? p.grnT : accent),
                  ],
                ),
              ),
            ),
          ),
          if (change != null) ...[
            Divider(height: 1, thickness: 1, color: p.line),
            Pressable(
              onTap: change,
              semanticLabel: l.buanGoalChangeSemantics,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(_radius)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Text(
                      l.buanGoalChangeSemantics,
                      textAlign: TextAlign.center,
                      style: AppTypography.body(14, weight: FontWeight.w900, color: accent),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Yüzde halkası (54 px): açık iz üstünde [color] yay, ortada "%17". Büyük yazıda yüzde halkaya sığacak kadar küçülür.
class GoalRing extends StatelessWidget {
  const GoalRing({super.key, required this.percent, required this.color, this.size = 54});

  final int percent;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(value: percent / 100, track: p.isDark ? p.line : p.sf2, color: color),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(context.l10n.buanGoalPercent(percent), style: AppTypography.number(13, weight: FontWeight.w900, color: p.ink)),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.value, required this.track, required this.color});

  final double value;
  final Color track, color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arc, 0, 2 * pi, false, paint..color = track);
    final v = value.clamp(0.0, 1.0);
    if (v <= 0) return;
    // En az bir nokta görünür (%1'in altı boş halka sanılmasın).
    canvas.drawArc(arc, -pi / 2, 2 * pi * max(v, .02), false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.track != track || old.color != color;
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
