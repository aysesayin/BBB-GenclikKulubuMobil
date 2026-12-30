import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../app_tour.dart';

/// Tur katmanı: ekran kararır, [target] kutusu açık kalır, yanında adımın kartı durur ("Geç" / "İleri").
/// Boşluğa dokunmak da ilerletir. Tam ekranı kaplar; [target] ekran koordinatlarındadır.
class TourOverlay extends StatelessWidget {
  const TourOverlay({
    super.key,
    required this.step,
    required this.index,
    required this.count,
    required this.target,
    required this.onNext,
    required this.onSkip,
  });

  final TourStep step;
  final int index, count;
  final Rect target;
  final VoidCallback onNext, onSkip;

  static const _gap = 12.0;
  static const _maxCardWidth = 420.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pad = MediaQuery.paddingOf(context);
    final reduce = context.reduceMotion;
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        final hole = target.inflate(6).intersect(Offset.zero & size);
        final above = hole.center.dy > size.height / 2;
        // Kart hedefin boş kalan yanında; büyük yazıda sığmazsa içi kayar, düğmeler görünür kalır.
        final room = above ? hole.top - _gap - pad.top - 8 : size.height - hole.bottom - _gap - pad.bottom - 8;
        final x = size.width <= 0 ? 0.0 : ((hole.center.dx / size.width) * 2 - 1).clamp(-1.0, 1.0);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: onNext,
                child: TweenAnimationBuilder<Rect?>(
                  tween: RectTween(end: hole),
                  duration: reduce ? Duration.zero : AppDurations.fast,
                  curve: Curves.easeOutCubic,
                  builder: (_, r, _) => CustomPaint(
                    painter: _ScrimPainter(hole: r ?? hole, scrim: p.night.withValues(alpha: .72), ring: p.cta),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: above ? null : hole.bottom + _gap,
              bottom: above ? size.height - hole.top + _gap : null,
              child: Align(
                alignment: Alignment(x, 0),
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: _maxCardWidth, maxHeight: room < 120 ? 120 : room),
                  child: AnimatedSwitcher(
                    duration: reduce ? Duration.zero : AppDurations.fast,
                    child: _StepCard(key: ValueKey(step.spot), step: step, index: index, count: count, onNext: onNext, onSkip: onSkip),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({super.key, required this.step, required this.index, required this.count, required this.onNext, required this.onSkip});

  final TourStep step;
  final int index, count;
  final VoidCallback onNext, onSkip;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final last = index == count - 1;
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    final buttonSize = easy ? AppButtonSize.large : AppButtonSize.medium;
    return Semantics(
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          boxShadow: [BoxShadow(color: p.shadowColor, blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ExcludeSemantics(
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(13)),
                            alignment: Alignment.center,
                            child: AppIcon(step.icon, size: 22, color: p.teal),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.tourStepCounter(index + 1, count),
                                style: AppTypography.body(13, weight: FontWeight.w800, color: p.teal, height: 1.3),
                              ),
                              Semantics(
                                header: true,
                                child: Text(step.title, style: AppTypography.display(20, color: p.ink, height: 1.15)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(step.body, style: AppTypography.body(15, color: p.ink, height: 1.4)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (last)
                  const SizedBox.shrink()
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 72),
                    child: AppButton.text(label: l.tourSkip, size: buttonSize, expand: false, onPressed: onSkip),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 120),
                  child: AppButton(
                    label: last ? l.tourDone : l.tourNext,
                    size: buttonSize,
                    expand: false,
                    onPressed: () {
                      Haptics.selection();
                      onNext();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Karartma + hedefin çevresinde açıklık ve halka.
class _ScrimPainter extends CustomPainter {
  const _ScrimPainter({required this.hole, required this.scrim, required this.ring});

  final Rect hole;
  final Color scrim, ring;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(hole, Radius.circular(hole.shortestSide / 2 < 20 ? hole.shortestSide / 2 : 20));
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRRect(r)),
      Paint()..color = scrim,
    );
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = ring,
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole || old.scrim != scrim || old.ring != ring;
}
