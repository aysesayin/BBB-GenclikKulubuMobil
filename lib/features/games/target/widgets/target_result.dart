import 'package:flutter/material.dart';

import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../core/utils/formatters.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart' show GameTextX;
import '../../widgets/tour_next_button.dart';
import '../view_model/target_view_model.dart';
import 'step_list.dart';

/// Sonuç: ortak panel. İsabette "Tam isabet!", hedef / adım / süre ve oyuncunun adımları; pes edilen günde en yakın
/// sayı ve günün çözümü. Altında Günün Turu'nun sıradaki oyunu, paylaşım, puan satırı ve yeni hedefe kalan süre.
class TargetResult extends StatelessWidget {
  const TargetResult({super.key, required this.vm, this.game});

  final TargetViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final won = vm.won;
    final steps = vm.steps;
    final name = game?.localTitle(l) ?? l.gameNameTarget;
    final day = dayLabelOf(vm.day, l.localeName);
    final target = Fmt.number(vm.target);
    final closest = Fmt.number(vm.closest);
    return GameResultPanel(
      success: won,
      badgeIcon: won ? GameIcons.target : null,
      headline: won ? l.gameTargetHit : l.gameFrameTryTomorrow,
      caption: won
          ? l.gameTargetWonBody(steps.length)
          : l.gameTargetLostBody(closest, Fmt.number((vm.closest - vm.target).abs())),
      stats: [
        GameStat(label: l.gameTargetStatTarget, value: target),
        if (won)
          GameStat(label: l.gameTargetStatSteps, value: '${steps.length}', countTo: steps.length)
        else
          GameStat(label: l.gameTargetStatNearest, value: closest, countTo: vm.closest),
        GameStat.time(label: l.gameFrameStatTime, value: vm.elapsed),
      ],
      preview: StepList(
        title: won ? l.gameTargetYourSolution : l.gameTargetDaySolution,
        steps: won ? steps : vm.puzzle.solution,
        target: vm.target,
      ),
      next: const TourNextButton(gameId: GameIds.target),
      shareText: won
          ? l.gameTargetShareWon(name, day, target, steps.length)
          : l.gameTargetShareLost(name, day, target, closest),
      game: game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
      nextAt: vm.nextPuzzleAt,
      clock: () => vm.now,
      onNextDay: vm.checkDay,
    );
  }
}
