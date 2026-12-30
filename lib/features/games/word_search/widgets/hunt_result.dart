import 'package:flutter/material.dart';

import '../../../../core/utils/day_key.dart' show dayLabelOf;
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_next_button.dart';
import '../view_model/word_search_view_model.dart';
import 'hunt_grid.dart';
import 'hunt_style.dart';

/// Sonuç: ortak panel. Süre, ipucu ve kelime sayısı; önizlemede çözülmüş ızgara (renkli kapsüllerle); "Sıradaki"
/// düğmesi, paylaşım ("Kelime Avı 17 Aralık · Spor · 2:14 🔎"), puan satırı ve yeni bulmacaya kalan süre.
///
/// Bulmaca hep kutlanır; ipucu şartı tutmadıysa altında nazik not ([GameThresholdNote]): puanlı oyunda "Puan için en
/// çok 2 ipucu gerekiyordu, 3 kullandın", değilse puandan söz etmeden.
class HuntResult extends StatelessWidget {
  const HuntResult({super.key, required this.vm, this.game});

  final WordSearchViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = huntThemeName(l, vm.theme);
    final time = GameStat.formatSeconds(vm.elapsed.inSeconds);
    final note = !vm.missedThreshold
        ? null
        : (game?.reward ?? 0) > 0
        ? l.gameHuntThresholdNoteReward(vm.threshold, vm.hints)
        : l.gameHuntThresholdNote(vm.threshold, vm.hints);
    return GameResultPanel(
      success: true,
      headline: l.gameFrameWon,
      caption: l.gameHuntResultBody(theme, vm.total),
      stats: [
        GameStat.time(label: l.gameFrameStatTime, value: vm.elapsed),
        GameStat(label: l.gameHuntStatHints, value: '${vm.hints}', countTo: vm.hints),
        GameStat(label: l.gameHuntStatWords, value: '${vm.foundCount}/${vm.total}'),
      ],
      preview: HuntGrid(puzzle: vm.puzzle, found: {...vm.found}, maxWidth: 300),
      note: note == null ? null : GameThresholdNote(text: note),
      next: const GameNextButton(gameId: GameIds.wordSearch),
      shareText: l.gameHuntShareText(dayLabelOf(vm.day, l.localeName), theme, time, vm.hints),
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
