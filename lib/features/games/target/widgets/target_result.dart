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

/// Sonuç: ortak panel. İsabette "Tam isabet!", hedef / adım / süre ve oyuncunun adımları; yeterince yakın sonuçla
/// bitirilen günde ([TargetViewModel.settled]) "Çok yakın!" (doğru), en yakın sayı ve günün çözümü; pes edilen günde en
/// yakın sayı ve günün çözümü (turda ve eşik > 0 ise altında "Günün Turu için hedefe 3 yakınlık yeterdi."). Altında Günün
/// Turu'nun sıradaki oyunu, paylaşım, puan satırı ve yeni hedefe kalan süre.
class TargetResult extends StatelessWidget {
  const TargetResult({super.key, required this.vm, this.game, this.inTour = false});

  final TargetViewModel vm;
  final Game? game;

  /// Oyun bugünün Günün Turu'nda (pes edilen günün eşik notu yalnız o zaman: yakın bitirme de yalnız turda var).
  final bool inTour;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final won = vm.won;
    final settled = vm.settled;
    final steps = vm.steps;
    final name = game?.localTitle(l) ?? l.gameNameTarget;
    final day = dayLabelOf(vm.day, l.localeName);
    final target = Fmt.number(vm.target);
    final closest = Fmt.number(vm.closest);
    final distance = Fmt.number(vm.distance);
    return GameResultPanel(
      success: vm.success,
      badgeIcon: vm.success ? GameIcons.target : null,
      headline: won ? l.gameTargetHit : (settled ? l.gameTargetSettledHeadline : l.gameFrameTryTomorrow),
      caption: won
          ? l.gameTargetWonBody(steps.length)
          : (settled ? l.gameTargetSettledBody(closest, distance) : l.gameTargetLostBody(closest, distance)),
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
      note: vm.gaveUp && inTour && vm.threshold > 0 ? GameThresholdNote(text: l.gameTargetThresholdTour(Fmt.number(vm.threshold))) : null,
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
