import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/utils/haptics.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../l10n/l10n.dart';

/// Hedef halkası: adım ikonu + sayı + "/ 8.000 adım".
class StepsGoalRing extends StatelessWidget {
  const StepsGoalRing({super.key, required this.steps, required this.goal, required this.progress, this.size = 196, this.stroke = 16});

  final int steps, goal;
  final double progress, size, stroke;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      label: l.taskStepsRingSemantics(Fmt.number(steps), Fmt.number(goal)),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress),
        duration: context.reduceMotion ? Duration.zero : AppDurations.countUp,
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => ProgressRing(value: v, size: size, stroke: stroke, color: p.grnT, track: p.grnS, child: child),
        // Büyük yazıda sayı halkanın dışına taşmaz, halkaya sığacak kadar küçülür (WCAG 1.4.4); değer etikette de var.
        child: Padding(
          padding: EdgeInsets.all(stroke + 2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(AppIcons.steps, size: 24, color: p.grnT),
                const SizedBox(height: 2),
                CountUpText(
                  value: steps,
                  style: AppTypography.number(44, height: 1.05, color: p.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  l.taskStepsOfGoal(Fmt.number(goal)),
                  style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Halkanın altındaki durum hapı: "Hedefe 1.760 adım kaldı", hedef tutunca dolu yeşil.
class StepsStatusPill extends StatelessWidget {
  const StepsStatusPill({super.key, required this.label, this.done = false});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 30),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      decoration: BoxDecoration(color: done ? p.secondary : p.grnS, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Text(
        label,
        textAlign: TextAlign.center,
        // Açık yeşil dolguda koyu temada da koyu metin (WCAG 1.4.3).
        style: AppTypography.body(13, weight: FontWeight.w900, color: done ? p.onTile : p.grnT),
      ),
    );
  }
}

/// Üçlü bilgi kutusu: ikon, değer ("4,7 km"), etiket ("Mesafe").
class StepsMetricTile extends StatelessWidget {
  const StepsMetricTile({super.key, required this.icon, required this.iconColor, required this.value, required this.label});

  final String icon;
  final Color iconColor;
  final String value, label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.all(12),
        radius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(icon, size: 18, color: iconColor),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(value, maxLines: 1, style: AppTypography.display(20, color: p.ink, height: 1.2)),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(12, color: p.mut),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sensöre erişilemediğinde açıklama kartı (web / izin reddi / donanım yok).
class StepsSensorNotice extends StatelessWidget {
  const StepsSensorNotice({super.key, required this.denied, this.onSettings, this.onRetry});

  final bool denied;
  final VoidCallback? onSettings, onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return AppCard(
      color: p.yelS,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(AppIcons.info, size: 22, color: p.warningText, strokeWidth: 2.4),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.taskStepsNoSensorTitle,
                  style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  !denied
                      ? l.taskStepsUnsupportedBody
                      : defaultTargetPlatform == TargetPlatform.iOS
                      ? l.taskStepsDeniedBodyIos
                      : l.taskStepsDeniedBody,
                  style: AppTypography.body(13, color: p.ink, height: 1.35),
                ),
                if (onSettings != null || onRetry != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (onSettings != null)
                        AppButton(
                          label: l.taskStepsOpenSettings,
                          onPressed: onSettings,
                          variant: AppButtonVariant.outlineInk,
                          size: AppButtonSize.small,
                          expand: false,
                        ),
                      if (onRetry != null)
                        AppButton.text(label: l.commonRetry, onPressed: onRetry, size: AppButtonSize.small, expand: false),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
