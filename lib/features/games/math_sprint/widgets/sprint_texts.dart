import '../../../../l10n/l10n.dart';
import '../data/sprint_question.dart';

/// Hızlı Hesap metinleri: seviye adları, işlemin okunuşu.
extension SprintTextsX on AppLocalizations {
  String sprintLevelName(SprintLevel level) => switch (level) {
    SprintLevel.addSmall => gameSprintLevelAddSmall,
    SprintLevel.addLarge => gameSprintLevelAddLarge,
    SprintLevel.times => gameSprintLevelTimes,
    SprintLevel.divide => gameSprintLevelDivide,
    SprintLevel.mixed => gameSprintLevelMixed,
  };

  String sprintOpWord(SprintOp op) => switch (op) {
    SprintOp.add => gameSprintOpAdd,
    SprintOp.sub => gameSprintOpSub,
    SprintOp.mul => gameSprintOpMul,
    SprintOp.div => gameSprintOpDiv,
  };

  /// Ekran okuyucu: "7 çarpı 8 kaç?".
  String sprintQuestionLabel(SprintQuestion q) => gameSprintQuestionLabel(q.a, sprintOpWord(q.op), q.b);
}
