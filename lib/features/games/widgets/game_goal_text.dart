import '../../../core/utils/formatters.dart';
import '../../../data/models/games/game.dart';
import '../../../l10n/l10n.dart';
import '../puzzle/widgets/puzzle_hud.dart' show puzzleLimitText;
import '../where/where_scoring.dart';

/// Nerede Bu? bir günde bu kadar fotoğraf sorar (hedef toplam puan olarak yazılır).
const _whereRounds = 3;

/// Oyunun puan koşulu, tek cümle ("4 grubu en çok 3 hatayla bul"). [threshold] panelin hedefi
/// (`GameSettings.thresholdOf`). "Nasıl puan alırım?" penceresi ve oyunun "Nasıl oynanır?" sayfası aynı cümleyi yazar.
/// Koşulu bilinmeyen oyunda null.
String? gameGoalText(AppLocalizations l, String gameId, int? threshold) {
  if (gameId == GameIds.chess) return l.gameGoalChessFull;
  if (threshold == null) return null;
  return switch (gameId) {
    GameIds.dailyWord => l.gameGoalWord(threshold),
    GameIds.whereIsIt => l.gameGoalWhere(Fmt.number(WhereScoring.goal(_whereRounds, threshold))),
    GameIds.puzzle => threshold > 0 ? l.gameGoalPuzzle(puzzleLimitText(l, threshold)) : l.gameGoalPuzzleAny,
    GameIds.groups => l.gameGoalGroups(threshold),
    GameIds.older => l.gameGoalOlder(threshold),
    GameIds.wordSearch => l.gameGoalHunt(threshold),
    GameIds.target => l.gameGoalTarget(threshold),
    GameIds.sudoku => l.gameGoalSudoku(threshold),
    GameIds.speedTap => l.gameGoalTap(threshold),
    GameIds.mathSprint => l.gameGoalSprint(threshold),
    GameIds.memory => l.gameGoalMemory(threshold),
    GameIds.merge2048 => l.gameGoalMerge(threshold),
    _ => null,
  };
}
