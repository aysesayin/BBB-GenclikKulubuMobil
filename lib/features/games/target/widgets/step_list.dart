import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/target_puzzle.dart';
import 'target_icons.dart';

/// Adım listesi kartı: başlık ve numaralı satırlar ("1  50 × 4 = 200"). Hedefe ulaşan satır yeşil, onay ikonlu.
/// Oyunda "Adımların", sonuçta "Senin çözümün" / "Günün çözümü".
class StepList extends StatelessWidget {
  const StepList({super.key, required this.title, required this.steps, required this.target});

  final String title;
  final List<TargetStep> steps;
  final int target;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GameSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: AppTypography.body(14, weight: FontWeight.w900, color: p.mut),
            ),
          ),
          const SizedBox(height: 10),
          for (final (i, s) in steps.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            _StepRow(index: i + 1, step: s, hit: s.result == target),
          ],
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.index, required this.step, required this.hit});

  final int index;
  final TargetStep step;
  final bool hit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final style = AppTypography.number(18, color: p.ink, height: 1.3);
    return Semantics(
      label: targetStepSpoken(l, step),
      child: ExcludeSemantics(
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: hit ? p.successSoft : p.sf2, shape: BoxShape.circle),
              child: Text(
                '$index',
                textScaler: TextScaler.noScaling,
                style: AppTypography.number(12, color: hit ? p.successText : p.mut),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${targetStepLeft(step)} '),
                    TextSpan(
                      text: Fmt.number(step.result),
                      style: style.copyWith(color: hit ? p.successText : p.teal),
                    ),
                  ],
                ),
                style: style,
              ),
            ),
            if (hit) ...[
              const SizedBox(width: 8),
              AppIcon(AppIcons.check, size: 18, color: p.successText, strokeWidth: 2.8),
            ],
          ],
        ),
      ),
    );
  }
}
