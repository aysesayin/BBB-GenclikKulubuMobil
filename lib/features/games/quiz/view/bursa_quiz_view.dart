import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/locale_controller.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/games_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../buan/tasks/quiz/widgets/quiz_parts.dart';
import '../../widgets/game_closed_screen.dart';
import '../../widgets/game_reward_note.dart';
import '../view_model/bursa_quiz_view_model.dart';
import 'quiz_tour_parts.dart';

/// Bursa Bilgi Yarışması — 10 soru, soru başına 15 sn (Kolay Mod'da süresiz). Canlıda sunucu turuyla oynanır: şık
/// seçilince sunucu denetler, doğru şık ve açıklama o an gelir.
class BursaQuizView extends StatelessWidget {
  const BursaQuizView({super.key, this.game});

  final Game? game;

  @override
  Widget build(BuildContext context) {
    final easy = context.easyMode;
    final l = context.l10n;
    return ChangeNotifierProvider(
      create: (_) => BursaQuizViewModel(
        sl<GamesRepository>(),
        gameId: game?.id ?? GameIds.quiz,
        timed: !easy,
        // Canlıda sunucu turu (`icerik/bilgi-yarismasi/tur`); gömülü banka yalnız demoda (ortak karar 0048).
        tour: ApiConfig.isLive,
        language: Localizations.localeOf(context).languageCode,
      ),
      child: _Screen(gameId: game?.id ?? GameIds.quiz, title: game?.localTitle(l) ?? l.gameNameQuiz),
    );
  }
}

class _Screen extends StatelessWidget {
  const _Screen({required this.gameId, required this.title});

  final String gameId, title;

  @override
  Widget build(BuildContext context) {
    final unavailable = context.select<BursaQuizViewModel, bool>((vm) => vm.unavailable);
    return unavailable ? GameClosedScreen(gameId: gameId) : Scaffold(body: _Body(title: title));
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<BursaQuizViewModel>();
    if (vm.startFailed) return QuizStartProblem(vm: vm, title: title);
    if (vm.loading || vm.rounds.isEmpty) return const _Loading();
    return vm.finished ? _Result(vm: vm) : _Question(vm: vm, title: title);
  }
}

/// Sorular sunucudan gelirken soru kartının iskeleti.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 72, 20, 20),
    child: Shimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SkeletonBox(height: 72, radius: 16),
          for (var i = 0; i < 4; i++) ...[const SizedBox(height: 12), const SkeletonBox(height: 56, radius: 14)],
        ],
      ),
    ),
  );
}

class _Question extends StatelessWidget {
  const _Question({required this.vm, required this.title});

  final BursaQuizViewModel vm;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final en = LocaleController.trOrEn(Localizations.localeOf(context).languageCode) == 'en';
    final round = vm.round;
    final options = round.options(en: en);
    final seconds = vm.secondsLeft;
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
                size: context.touchTarget,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                      ),
                    ),
                    Text(
                      l.gameQuizProgress(vm.index + 1, vm.total),
                      style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(l.gameQuizCorrectCount(vm.correctCount), style: AppTypography.number(14, color: p.mut)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: seconds == null
              ? Text(l.gameQuizNoTimer, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut))
              : _TimerRow(seconds: seconds, total: vm.secondsPerQuestion),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            children: [
              AppCard(
                radius: AppRadii.xl,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(round.question.text(en: en), style: AppTypography.display(22, height: 1.2, color: p.ink)),
                    const SizedBox(height: 16),
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      QuizOptionButton(
                        label: options[i],
                        mark: vm.markOf(i),
                        selected: vm.picked == i,
                        onTap: vm.canAnswer ? () => vm.answer(i) : null,
                      ),
                    ],
                  ],
                ),
              ),
              if (vm.picked != null || vm.answered) ...[
                const SizedBox(height: 16),
                QuizAnswerPanel(vm: vm, options: options, en: en),
              ],
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
          child: AppButton(label: vm.isLast ? l.gameQuizFinish : l.gameQuizNext, onPressed: vm.answered ? vm.next : null),
        ),
      ],
    );
  }

}

/// Kalan süre: çubuk + saniye. Son 5 saniyede kırmızı.
class _TimerRow extends StatelessWidget {
  const _TimerRow({required this.seconds, required this.total});

  final int seconds, total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final urgent = seconds <= 5;
    return Semantics(
      label: l.gameQuizSecondsSemantics(seconds),
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: seconds / total),
              duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 950),
              builder: (_, v, _) => AppProgressBar(value: v, height: 10, color: urgent ? p.errorText : p.primary),
            ),
          ),
          const SizedBox(width: 10),
          Text(l.gameQuizSeconds(seconds), style: AppTypography.number(14, color: urgent ? p.errorText : p.mut)),
        ],
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.vm});

  final BursaQuizViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final won = vm.success;
    return Stack(
      children: [
        Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 24, 24, 24 + MediaQuery.paddingOf(context).bottom),
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Blob(shape: BlobShape.f, color: p.mint, width: 220),
                    Mascot(mood: won ? MascotMood.celebrate : MascotMood.happy, size: 140),
                  ],
                ),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Text(
                    won ? l.gameQuizResultWin : l.gameQuizResultLose,
                    textAlign: TextAlign.center,
                    style: AppTypography.display(26, color: p.ink),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l.gameQuizResultScore(vm.correctCount, vm.total),
                  textAlign: TextAlign.center,
                  style: AppTypography.body(17, weight: FontWeight.w800, color: p.mut),
                ),
                if (!won) ...[
                  const SizedBox(height: 6),
                  Text(
                    l.gameQuizResultHint(vm.requiredCorrect),
                    textAlign: TextAlign.center,
                    style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut, height: 1.35),
                  ),
                ],
                const SizedBox(height: 12),
                if (vm.submitting)
                  Semantics(
                    liveRegion: true,
                    child: Text(l.commonLoading, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
                  )
                else if (vm.result case final r?)
                  GameRewardNote(result: r)
                else if (vm.submitFailed)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l.gameQuizSendFailed,
                      textAlign: TextAlign.center,
                      style: AppTypography.body(14, weight: FontWeight.w800, color: p.errorText),
                    ),
                  ),
                const SizedBox(height: 24),
                if (vm.submitFailed) ...[
                  AppButton(label: l.commonRetry, onPressed: vm.retrySubmit),
                  const SizedBox(height: 10),
                ],
                AppButton(
                  label: l.gameQuizPlayAgain,
                  variant: vm.submitFailed ? AppButtonVariant.outlineInk : AppButtonVariant.cta,
                  onPressed: vm.submitting
                      ? null
                      : () {
                          Haptics.selection();
                          vm.restart();
                        },
                ),
                const SizedBox(height: 10),
                AppButton(label: l.gameQuizBack, variant: AppButtonVariant.outlineInk, onPressed: () => Navigator.of(context).maybePop()),
              ],
            ),
          ),
        ),
        Positioned.fill(child: CelebrationOverlay(play: won)),
      ],
    );
  }
}
