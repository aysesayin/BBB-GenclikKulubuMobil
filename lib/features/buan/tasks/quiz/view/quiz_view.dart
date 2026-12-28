import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../core/base/base_view.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/di/locator.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/theme/ui_prefs_controller.dart';
import '../../../../../core/utils/a11y.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/utils/image_sizing.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan_tasks/quiz.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../../../../l10n/l10n.dart';
import '../view_model/quiz_view_model.dart';
import '../widgets/quiz_parts.dart';
import '../widgets/quiz_summary.dart';
import '../widgets/quiz_texts.dart';

/// E10 · Cevapla Kazan. [taskId]: bilgi yarışması görev kodu (rota `?gorev=<kod>`); yoksa ilk yapılabilir yarışma.
/// Canlıda yarışma görevi yoksa sayfa açık durmaz (geri döner ya da BU'AN'a gider; "Yakında" çizilmez).
class QuizView extends StatelessWidget {
  const QuizView({super.key, this.taskId});

  final String? taskId;

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => QuizViewModel(sl<QuizRepository>(), taskId: taskId)..load(), child: const _Body());
}

/// Kolay Mod açık mı? Ayar sağlayıcısı yoksa (ör. tek ekran testleri) kapalı sayılır.
bool _easyMode(BuildContext context) => context.select<UiPrefsController?, bool>((c) => c?.easyMode ?? false);

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final QuizViewModel _vm = context.read<QuizViewModel>();

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onVm);
  }

  void _onVm() {
    if (!mounted) return;
    if (_vm.error case final e?) {
      _vm.clearError();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(quizErrorMessage(context.l10n, e))));
    }
  }

  @override
  void dispose() {
    _vm.removeListener(_onVm);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<QuizViewModel>();
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    // Yarışmaya özgü başlatma hataları (günlük sınır, kapalı, hesap bağlı değil …) anlamlı metinle; diğerleri genel
    // hata ekranında.
    final startProblem = switch (vm.state) {
      ViewError(:final error, cached: null) => quizErrorText(l, error),
      _ => null,
    };
    final Widget body;
    if (vm.sessionLost case final lost?) {
      body = _Problem(
        key: const ValueKey('lost'),
        title: l.taskQuizSessionLostTitle,
        message: quizErrorMessage(l, lost),
        action: l.taskQuizRestart,
        onAction: vm.load,
      );
    } else if (startProblem != null) {
      body = _Problem(key: const ValueKey('problem'), title: l.taskQuizErrorTitle, message: startProblem, action: l.commonRetry, onAction: vm.load);
    } else {
      body = ViewStateBuilder<Quiz?>(
        state: vm.state,
        onRetry: vm.load,
        skeleton: (_) => const _Skeleton(),
        empty: (_) {
          final (title, message) = quizClosedTexts(l, vm.closed, locale: locale);
          return Column(
            children: [
              AppBackHeader(title: l.taskQuizTitle, onBack: () => leaveQuiz(context)),
              Expanded(
                child: EmptyState(title: title, message: message, ctaLabel: l.commonBack, onCta: () => leaveQuiz(context)),
              ),
            ],
          );
        },
        builder: (context, quiz, {required offline}) => quiz == null
            ? const SizedBox.shrink()
            : vm.finished
            ? QuizSummary(
                correct: vm.resultCorrect,
                total: vm.resultTotal,
                awarded: vm.awardedTotal,
                passed: vm.passed,
                passThreshold: vm.passThreshold,
                pending: vm.pendingPoints,
                remaining: vm.remainingAfter,
                onRetry: vm.load,
                onBack: () => leaveQuiz(context),
              )
            : _Question(vm: vm, quiz: quiz),
      );
    }
    return LeaveWhenUnavailable(
      unavailable: vm.unavailable,
      fallback: Routes.buan,
      child: Scaffold(
        body: AnimatedSwitcher(duration: const Duration(milliseconds: 150), child: body),
      ),
    );
  }
}

/// Yarışma açılamadı ya da yarıda kaldı: başlık + neden + tek eylem (yeniden dene / yeniden başlat).
class _Problem extends StatefulWidget {
  const _Problem({super.key, required this.title, required this.message, required this.action, required this.onAction});

  final String title, message, action;
  final VoidCallback onAction;

  @override
  State<_Problem> createState() => _ProblemState();
}

class _ProblemState extends State<_Problem> {
  @override
  void initState() {
    super.initState();
    // Soru ekranı yerine geldi, odak kayboldu: neden ekran okuyucuya söylenir (WCAG 4.1.3).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.announce('${widget.title}. ${widget.message}');
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AppBackHeader(title: context.l10n.taskQuizTitle, onBack: () => leaveQuiz(context)),
      Expanded(
        child: EmptyState(
          title: widget.title,
          message: widget.message,
          ctaLabel: widget.action,
          onCta: widget.onAction,
          mood: MascotMood.surprised,
        ),
      ),
    ],
  );
}

class _Question extends StatelessWidget {
  const _Question({required this.vm, required this.quiz});

  final QuizViewModel vm;
  final Quiz quiz;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final q = vm.question!;
    final easy = _easyMode(context);
    // Ekran okuyucu, Kolay Mod ya da "Mesajlar kendiliğinden kapanmasın": süre iki katı (WCAG 2.2.1; sunucu bu payı
    // kabul eder).
    final extended = easy || context.keepMessagesOpen;
    final threshold = quiz.passThreshold;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(8, MediaQuery.paddingOf(context).top + 8, 20, 0),
          child: Row(
            children: [
              AppIconButton(
                icon: AppIcons.close,
                semanticLabel: l.commonClose,
                size: easy ? 56 : 44,
                onPressed: () => leaveQuiz(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l.taskQuizProgress(quiz.title, vm.index + 1, vm.total),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                      ),
                    ),
                    if (threshold != null)
                      Text(
                        l.taskQuizPassHint(threshold),
                        style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              BuanPointsBadge(points: quiz.reward, height: 32),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: QuizTimerBar(
            key: ValueKey(q.id),
            seconds: vm.questionSeconds(extended: extended),
            // Gönderilen seçimin sonucu beklenirken (yeniden gönderim dahil) sayaç durur.
            stopped: vm.optionsLocked,
            onTimeUp: vm.timeUp,
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            children: [
              AppCard(
                radius: AppRadii.xl,
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Kolay Mod'da görsel yok: soru ve şıklar ekrana sığsın.
                    if (!easy) ...[
                      // Soru görselinin alt metni yok (sunucu alanı gerekiyor): adsız "görsel" okunmasın (WCAG 1.1.1).
                      if (q.imageUrl case final url?)
                        ExcludeSemantics(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: CachedNetworkImage(
                              imageUrl: url,
                              height: 130,
                              fit: BoxFit.cover,
                              memCacheWidth: imageCacheWidth(context, height: 130),
                              errorWidget: (_, _, _) => const QuizIllustration(),
                            ),
                          ),
                        )
                      else
                        const ExcludeSemantics(child: QuizIllustration()),
                      const SizedBox(height: 16),
                    ],
                    // Yeni soru ekran okuyucuda kendiliğinden okunur.
                    Semantics(
                      liveRegion: true,
                      child: Text(q.text, style: AppTypography.display(easy ? 22 : 24, height: 1.15, color: p.ink)),
                    ),
                    const SizedBox(height: 16),
                    _Options(vm: vm, question: q, single: easy),
                  ],
                ),
              ),
              if (vm.answered) ...[
                const SizedBox(height: 16),
                // Soru sunucuda başka bir seçimle kayıtlı: sonuç bilinmiyor, nötr not.
                if (vm.answeredUnknown)
                  QuizFeedback(text: l.taskQuizAnsweredUnknown, correct: null)
                else
                  QuizFeedback(text: _feedback(l), correct: vm.isCorrect),
              ] else if (vm.awaitingRetry) ...[
                const SizedBox(height: 16),
                QuizFeedback(text: vm.canFinishEarly ? l.taskQuizClosedMidway : l.taskQuizSendFailed, correct: null),
              ],
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 40 + MediaQuery.paddingOf(context).bottom),
          child: vm.awaitingRetry ? _RetryActions(vm: vm) : AppButton(
            label: vm.isLast ? l.taskQuizFinish : l.taskQuizNext,
            busy: vm.completing,
            onPressed: vm.answered && !vm.completing ? vm.next : null,
          ),
        ),
      ],
    );
  }

  String _feedback(AppLocalizations l) {
    final r = vm.result!;
    final info = r.explanation;
    final hasInfo = info != null && info.isNotEmpty;
    if (vm.isCorrect) {
      // Canlıda soru başına puan yok (puan bitişte); mock'ta varsa tutar da yazılır.
      if (r.awarded > 0) {
        final amount = l.buanAmount(Fmt.signed(r.awarded));
        return hasInfo ? l.taskQuizFeedbackCorrectInfo(info, amount) : l.taskQuizFeedbackCorrect(amount);
      }
      return hasInfo ? '${l.taskQuizFeedbackRight} $info' : l.taskQuizFeedbackRight;
    }
    final answer = vm.correctLabel ?? '';
    final base = vm.timedOut ? l.taskQuizTimeUp(answer) : l.taskQuizFeedbackWrong(answer);
    return hasInfo ? '$base $info' : base;
  }
}

/// Gönderim başarısız: aynı seçimi yeniden gönder; yarışma kapandıysa (503) "Yarışmayı bitir" de.
class _RetryActions extends StatelessWidget {
  const _RetryActions({required this.vm});

  final QuizViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final busy = vm.submitting || vm.completing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(label: l.taskQuizResend, busy: vm.submitting, onPressed: busy ? null : vm.retrySubmit),
        if (vm.canFinishEarly) ...[
          const SizedBox(height: 10),
          AppButton.outline(
            label: l.taskQuizFinishNow,
            size: AppButtonSize.large,
            busy: vm.completing,
            onPressed: busy ? null : vm.finishNow,
          ),
        ],
      ],
    );
  }
}

class _Options extends StatelessWidget {
  const _Options({required this.vm, required this.question, required this.single});

  final QuizViewModel vm;
  final QuizQuestion question;

  /// Kolay Mod: her şık tam genişlikte, alt alta ve daha yüksek.
  final bool single;

  @override
  Widget build(BuildContext context) {
    final opts = question.options;
    // Gönderilen seçimin sonucu bilinmiyorsa başka şık gönderilmez (sunucu her soruya tek cevap alır).
    final locked = vm.optionsLocked;
    Widget cell(QuizOption o) => QuizOptionButton(
      label: o.label,
      mark: vm.markOf(o.id),
      selected: vm.picked == o.id,
      height: single ? 72 : 64,
      onTap: locked ? null : () => vm.answer(o.id),
    );
    if (single) {
      return Column(
        children: [
          for (final (i, o) in opts.indexed) ...[if (i > 0) const SizedBox(height: 10), cell(o)],
        ],
      );
    }
    return Column(
      children: [
        for (var i = 0; i < opts.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: cell(opts[i])),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < opts.length ? cell(opts[i + 1]) : const SizedBox.shrink()),
            ],
          ),
        ],
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: ListView(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 64, 20, 0),
      children: const [
        SkeletonBox(height: 10),
        SizedBox(height: 24),
        SkeletonBox(height: 130, radius: 20),
        SizedBox(height: 16),
        SkeletonBox(height: 28),
        SizedBox(height: 16),
        SkeletonBox(height: 64, radius: 20),
        SizedBox(height: 10),
        SkeletonBox(height: 64, radius: 20),
      ],
    ),
  );
}
