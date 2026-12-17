import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/math_sprint_view_model.dart';

/// Üst sayaçlar (çerçevenin bilgi hapları): kalan süre, doğru sayısı, seri; altında süre çubuğu. Son saniyelerde süre
/// hapı ve çubuk uyarı rengine döner. Dar ekranda / büyük yazıda haplar alt satıra iner.
class SprintHud extends StatelessWidget {
  const SprintHud({super.key, required this.vm});

  final MathSprintViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final hurry = vm.hurry;
    // Sayı değişince hap kısa bir zıplama yapar (hareket azaltılmışsa yapmaz).
    Widget bump(Object key, Widget child) =>
        GamePopIn(key: ValueKey(key), from: .88, duration: const Duration(milliseconds: 220), child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GameStatBar(
          children: [
            GameStatChip(
              icon: AppIcons.clock,
              value: '${vm.secondsLeft}',
              label: l.gameSprintSecondsUnit,
              alert: hurry,
              semanticLabel: l.gameSprintTimeLabel(vm.secondsLeft),
            ),
            bump(
              'correct-${vm.correct}',
              GameStatChip(
                icon: AppIcons.check,
                color: p.successText,
                value: '${vm.correct}',
                label: l.gameSprintCorrectUnit,
                semanticLabel: l.gameSprintCorrectCount(vm.correct),
              ),
            ),
            bump(
              'streak-${vm.streak}',
              GameStatChip(
                icon: AppIcons.flame,
                color: vm.streak >= 2 ? p.warningText : p.mut,
                value: '${vm.streak}',
                label: l.gameSprintStreakUnit,
                semanticLabel: l.gameSprintStreak(vm.streak),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Çubuk her karede kalan süreyi izler; anlamını süre hapı taşır. Sabit kutu: her karedeki değişim yalnız çubuğu
        // yeniden yerleştirir, ekranın geri kalanını değil.
        SizedBox(
          height: 10,
          child: ExcludeSemantics(
            child: ValueListenableBuilder<double>(
              valueListenable: vm.progress,
              builder: (context, v, _) => AppProgressBar(
                value: v,
                height: 10,
                color: hurry ? p.error : null,
                gradient: hurry ? null : p.heroGradient,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
