import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/network/app_exception.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan/buan_task.dart';
import '../../../../../data/models/buan_tasks/quiz.dart';
import '../../../../../l10n/l10n.dart';

/// Yarışma uçlarının hata kodu → kullanıcı metni (sözleşme §6.10). Tanınmayan hata için null: genel mesaj kullanılır.
String? quizErrorText(AppLocalizations l, AppException e) => switch (e.code) {
  QuizCodes.expired => l.taskQuizErrExpired,
  QuizCodes.invalid => l.taskQuizErrInvalid,
  QuizCodes.dailyLimit => l.taskQuizErrDailyLimit,
  QuizCodes.closed => l.taskQuizErrClosed,
  QuizCodes.alreadyAnswered => l.taskQuizErrAnswered,
  QuizCodes.notLinked => l.taskQuizErrNotLinked,
  QuizCodes.pointsOff => l.taskQuizErrPointsOff,
  QuizCodes.periodFull => l.taskQuizEmptyTitle,
  QuizCodes.ageMismatch => l.taskQuizAgeTitle,
  QuizCodes.rateLimit => l.errorRateLimit,
  _ => null,
};

/// [quizErrorText], yoksa uygulamanın genel hata metni.
String quizErrorMessage(AppLocalizations l, AppException e) => quizErrorText(l, e) ?? errorMessageFor(l, e);

/// Yarışma açılamadığında (hak doldu, yaş uygun değil, bitti) boş durumun başlığı ve metni.
(String title, String body) quizClosedTexts(AppLocalizations l, Quiz? quiz, {required String locale}) {
  if (quiz == null) return (l.taskQuizEmptyTitle, l.taskQuizEmptyBody(2));
  if (quiz.lock == BuanTaskLock.age) return (l.taskQuizAgeTitle, l.taskQuizAgeBody);
  if (quiz.availableAgainAt case final at?) {
    final d = at.toLocal();
    return (l.taskQuizEmptyTitle, l.taskQuizEmptyNext('${Fmt.dayMonth(d, locale)} ${Fmt.time(d, locale)}'));
  }
  if (quiz.lock == BuanTaskLock.limit) return (l.taskQuizDoneTitle, l.taskQuizDoneBody);
  return (l.taskQuizEmptyTitle, l.taskQuizEmptyBody(quiz.weeklyLimit));
}

/// Yarışma ekranından çıkış: itilerek açıldıysa geri, derin bağlantıyla açıldıysa BU'AN.
void leaveQuiz(BuildContext context) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.pop();
  } else {
    GoRouter.maybeOf(context)?.go(Routes.buan);
  }
}
