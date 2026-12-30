import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart';
import '../view_model/math_sprint_view_model.dart';

/// Sonuç: ortak panel. Yeni rekorda kupa ve vurgulu "Yeni rekor!" hapı; doğru, yanlış, doğruluk ve en iyi sayarak
/// gelir; önizlemede rekor kartı (rekora kalan doğru ya da önceki rekor, en uzun seri), "Tekrar oyna" ve paylaşım.
/// Hedef tuttuysa puan satırı, tutmadıysa (ve puan hâlâ alınabiliyorsa) nedeni. Günlük değil: geri sayım yok.
class SprintResult extends StatelessWidget {
  const SprintResult({super.key, required this.vm, required this.onPlayAgain, this.game});

  final MathSprintViewModel vm;
  final VoidCallback onPlayAgain;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final acc = vm.accuracyPercent;
    final previous = vm.previousBest;
    final caption = vm.newRecord
        ? (previous == null ? l.gameSprintCaptionFirst(vm.correct) : l.gameSprintCaptionNewRecord(vm.correct))
        : (previous == null ? l.gameSprintCaptionZero : l.gameSprintCaptionBest(previous));
    return GameResultPanel(
      success: vm.newRecord,
      highlight: vm.newRecord ? l.gameSprintNewRecord : null,
      headline: l.gameSprintOverTitle,
      caption: caption,
      badgeIcon: vm.newRecord ? null : AppIcons.clock,
      stats: [
        GameStat(label: l.gameFrameStatCorrect, value: '${vm.correct}', countTo: vm.correct, icon: AppIcons.check),
        GameStat(label: l.gameSprintStatWrong, value: '${vm.wrong}', countTo: vm.wrong, icon: AppIcons.close),
        GameStat(
          label: l.gameSprintStatAccuracy,
          value: l.gameSprintPercent(acc),
          countTo: acc,
          format: l.gameSprintPercent,
          icon: GameIcons.target,
        ),
        GameStat(label: l.gameFrameStatBest, value: '${vm.best}', countTo: vm.best, icon: AppIcons.trophy),
      ],
      preview: _RecordCard.shows(vm) ? _RecordCard(vm: vm) : null,
      note: vm.goalMet || earnableNow(game) <= 0 ? null : GameThresholdNote(text: l.gameGoalMissedSprint(vm.threshold)),
      next: AppButton(label: l.gameSprintPlayAgain, icon: AppIcons.refresh, onPressed: onPlayAgain),
      shareText: l.gameSprintShareText(vm.correct, acc),
      game: game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
    );
  }
}

/// Rekor kartı. Rekor geçilmediyse rekor, ilerleme çubuğu ve geçmek için gereken doğru; yeni rekorda önceki rekor.
/// Altında en uzun seri (2 ve üstü).
class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.vm});

  final MathSprintViewModel vm;

  /// Söyleyecek bir şey var mı (önceki rekor ya da seri); yoksa önizleme hiç verilmez.
  static bool shows(MathSprintViewModel vm) => vm.previousBest != null || vm.bestStreak >= 2;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final previous = vm.previousBest;
    final streak = vm.bestStreak >= 2 ? l.gameSprintBestStreak(vm.bestStreak) : null;
    final chasing = !vm.newRecord && previous != null;
    final title = chasing
        ? l.gameSprintRecord(previous)
        : vm.newRecord && previous != null
        ? l.gameSprintPreviousRecord(previous)
        : null;
    final small = AppTypography.body(13, weight: FontWeight.w800, color: p.mut);
    return GameSurface(
      padding: const EdgeInsets.all(16),
      radius: AppRadii.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Row(
              children: [
                AppIcon(AppIcons.trophy, size: 22, color: p.accentText),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                  ),
                ),
              ],
            ),
          if (chasing) ...[
            const SizedBox(height: 10),
            AppProgressBar(
              value: previous == 0 ? 0 : vm.correct / previous,
              height: 8,
              gradient: p.heroGradient,
              semanticsLabel: l.gameSprintRecord(previous),
              semanticsValue: l.gameSprintCorrectCount(vm.correct),
            ),
            const SizedBox(height: 8),
            Text(l.gameSprintToBeat(previous - vm.correct + 1), style: small),
          ],
          if (streak != null) ...[
            if (title != null) const SizedBox(height: 4),
            Row(
              children: [
                AppIcon(AppIcons.flame, size: 16, color: p.warningText, fill: p.warning),
                const SizedBox(width: 6),
                Expanded(child: Text(streak, style: small)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
