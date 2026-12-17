import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';

/// Seri ve en iyi seri çipleri (çerçevenin [GameStatChip]'i). Seri artınca seri çipi kısa bir zıplama yapar
/// ("Hareketi azalt"ta yapmaz). Ekran okuyucu ikisini tek düğümde okur: "Seri: 3, En iyi: 5".
class OlderStatChips extends StatefulWidget {
  const OlderStatChips({super.key, required this.streak, required this.best});

  final int streak, best;

  @override
  State<OlderStatChips> createState() => _OlderStatChipsState();
}

class _OlderStatChipsState extends State<OlderStatChips> with SingleTickerProviderStateMixin {
  late final AnimationController _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.12).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 60),
  ]).animate(_bump);

  @override
  void didUpdateWidget(OlderStatChips old) {
    super.didUpdateWidget(old);
    if (widget.streak > old.streak && !context.reduceMotion) _bump.forward(from: 0);
  }

  @override
  void dispose() {
    _bump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      container: true,
      label: '${l.gameOlderStreak(widget.streak)}, ${l.gameOlderBest(widget.best)}',
      excludeSemantics: true,
      child: GameStatBar(
        children: [
          ScaleTransition(
            scale: _scale,
            child: GameStatChip(icon: AppIcons.flame, color: p.warningText, value: '${widget.streak}', label: l.gameOlderChipStreak),
          ),
          GameStatChip(icon: AppIcons.trophy, color: p.accentText, value: '${widget.best}', label: l.gameOlderChipBest),
        ],
      ),
    );
  }
}

/// Ödüle giden yol: [goal] parçalı çubuk (seri kadarı dolu; hedef panelden, 10'dan büyükse tek parça dolan çubuk) ve
/// altında "Üst üste 5 doğruya +20 BUAN". Hedefe ulaşınca çubuk yeşile döner ve ✓ çıkar. Çubuk süs: ekran okuyucu
/// yalnız yazıyı okur.
class OlderRewardTrack extends StatelessWidget {
  const OlderRewardTrack({super.key, required this.streak, required this.goal, required this.reward});

  final int streak, goal, reward;

  /// Bundan fazla hedefte parçalar çok incelir: tek çubuk.
  static const maxSegments = 10;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final done = streak >= goal;
    final filled = math.min(streak, goal);
    final d = context.reduceMotion ? Duration.zero : GameSurface.toneDuration;
    final fill = done ? p.success : p.buanFill;
    Widget bar(Color color) => AnimatedContainer(
      duration: d,
      height: 6,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadii.pill)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Row(
              children: [
                if (goal <= maxSegments)
                  for (var i = 0; i < goal; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(child: bar(i < filled ? fill : p.line)),
                  ]
                else
                  Expanded(
                    child: Stack(
                      children: [
                        bar(p.line),
                        FractionallySizedBox(widthFactor: filled / goal, child: bar(fill)),
                      ],
                    ),
                  ),
                const SizedBox(width: 8),
                AppIcon(done ? AppIcons.check : AppIcons.gift, size: 16, color: done ? p.successText : p.buanFill, strokeWidth: 2.4),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l.gameOlderRewardHint(goal, Fmt.number(reward)),
          textAlign: TextAlign.center,
          style: AppTypography.body(13, weight: FontWeight.w800, color: p.accentText),
        ),
      ],
    );
  }
}
