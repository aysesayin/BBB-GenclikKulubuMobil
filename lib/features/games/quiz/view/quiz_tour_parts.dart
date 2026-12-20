import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../../buan/tasks/quiz/widgets/quiz_parts.dart';
import '../view_model/bursa_quiz_view_model.dart';

/// Şık seçildikten sonraki alan: denetim sürerken durum, cevaplanınca geri bildirim (doğru/yanlış, doğru şık, varsa
/// açıklama), hata olunca mesaj ve eylem ("Yeniden gönder" aynı şıkla, tur düştüyse "Yeni tur").
class QuizAnswerPanel extends StatelessWidget {
  const QuizAnswerPanel({super.key, required this.vm, required this.options, required this.en});

  final BursaQuizViewModel vm;
  final List<String> options;
  final bool en;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    if (vm.checking) {
      return Semantics(
        liveRegion: true,
        child: Text(l.gameQuizChecking, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
      );
    }
    final problem = vm.problem;
    if (problem == QuizProblem.alreadyChecked) return QuizFeedback(text: l.gameQuizAlreadyChecked, correct: null);
    if (vm.answered) return QuizFeedback(text: feedback(l), correct: vm.isCorrect);
    if (problem == null || vm.picked == null) return const SizedBox.shrink();
    final wait = vm.retryInSeconds;
    final (message, action, onAction) = switch (problem) {
      QuizProblem.rateLimited => (
        wait > 0 ? l.gameQuizRateLimited(wait) : l.gameQuizRateLimitedReady,
        l.gameQuizResend,
        wait > 0 ? null : vm.resend,
      ),
      QuizProblem.tourLost || QuizProblem.dailyLimit || QuizProblem.closed => (l.gameQuizTourLost, l.gameQuizNewTour, vm.restart),
      _ => (l.gameQuizCheckFailed, l.gameQuizResend, vm.resend),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuizFeedback(text: message, correct: null),
        const SizedBox(height: 10),
        AppButton(label: action, variant: AppButtonVariant.outlineInk, onPressed: onAction),
      ],
    );
  }

  /// Doğru → "Doğru! {bilgi}"; yanlış → "Doğru cevap: …"; süre dolunca canlıda doğru şık bilinmez (denetlenmedi).
  String feedback(AppLocalizations l) {
    final info = vm.info(en: en) ?? '';
    final slot = vm.correctSlot;
    final answer = slot == null ? null : options[slot];
    final text = switch ((vm.isCorrect, vm.timedOut, answer)) {
      (true, _, _) => l.gameQuizFeedbackCorrect(info),
      (false, true, null) => l.gameQuizFeedbackTimeUpPlain,
      (false, true, final a?) => l.gameQuizFeedbackTimeUp(a, info),
      (false, false, final a?) => l.gameQuizFeedbackWrong(a, info),
      (false, false, null) => l.gameQuizAlreadyChecked,
    };
    return text.trim();
  }
}

/// Tur başlatılamadı: günlük sınır (yeniden deneme yok), hız sınırı (süre dolunca) ya da bağlantı hatası.
class QuizStartProblem extends StatelessWidget {
  const QuizStartProblem({super.key, required this.vm, required this.title});

  final BursaQuizViewModel vm;
  final String title;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final wait = vm.retryInSeconds;
    final (message, retry) = switch (vm.problem) {
      QuizProblem.dailyLimit => (l.gameQuizDailyLimit, false),
      QuizProblem.rateLimited => (wait > 0 ? l.gameQuizRateLimited(wait) : l.gameQuizRateLimitedReady, wait == 0),
      _ => (l.gameQuizStartFailed, true),
    };
    return Column(
      children: [
        AppBackHeader(title: title, titleSize: 24),
        Expanded(
          child: EmptyState(
            title: title,
            message: message,
            ctaLabel: vm.problem == QuizProblem.dailyLimit ? l.gameQuizBack : l.commonRetry,
            onCta: vm.problem == QuizProblem.dailyLimit ? () => Navigator.of(context).maybePop() : (retry ? vm.restart : null),
          ),
        ),
      ],
    );
  }
}
