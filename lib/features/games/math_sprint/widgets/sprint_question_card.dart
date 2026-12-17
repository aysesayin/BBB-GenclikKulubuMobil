import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/sprint_question.dart';
import '../view_model/math_sprint_view_model.dart';
import 'sprint_texts.dart';

/// Ortadaki büyük kart: üstte seviye ve kısa uyarılar ("−3 sn", "Son saniyeler!"), ortada işlem ("7 × 8 = ?"), altta
/// beş seviyelik ilerleme çizgisi.
/// Geri sayımda 3-2-1, duraklatmada "Duraklatıldı" gösterir. Yanlış cevaptan sonra "?" yerine doğru cevap yeşil yazar.
class SprintQuestionCard extends StatelessWidget {
  const SprintQuestionCard({super.key, required this.vm});

  final MathSprintViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final q = vm.question;
    final Widget content = switch (vm.phase) {
      SprintPhase.paused => const _Paused(),
      SprintPhase.running when q != null => _Question(question: q, revealed: vm.revealing),
      _ => _Countdown(value: vm.countdown),
    };
    final tag = vm.penaltyVisible
        ? _Tag(text: l.gameSprintPenalty(MathSprintViewModel.penalty.inSeconds), fill: p.errorSoft, ink: p.errorText)
        : vm.hurry
        ? _Tag(text: l.gameSprintHurry, fill: p.warningSoft, ink: p.warningText)
        : null;
    return GameSurface(
      radius: AppRadii.card,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Seviye solda, uyarı sağda; büyük yazıda sığmazsa uyarı alt satıra iner.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                GamePopIn(
                  key: ValueKey(vm.level),
                  from: .9,
                  child: Text(
                    '${context.upper(l.gameSprintLevel(vm.level.number))} · ${context.upper(l.sprintLevelName(vm.level))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(12, weight: FontWeight.w900, color: p.mut),
                  ),
                ),
                ?tag,
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(child: content),
          const SizedBox(height: 8),
          _LevelTrack(level: vm.level),
        ],
      ),
    );
  }
}

/// Kartın altında beş seviye çizgisi: geçilenler ve şimdiki renkli, kalanlar soluk (süs; seviyeyi üst satır söyler).
class _LevelTrack extends StatelessWidget {
  const _LevelTrack({required this.level});

  final SprintLevel level;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final colors = [p.teal, p.grnT, p.accentText, p.purT, p.pinkT];
    return ExcludeSemantics(
      child: Row(
        children: [
          for (final l in SprintLevel.values) ...[
            if (l.index > 0) const SizedBox(width: 6),
            Expanded(
              child: AnimatedContainer(
                duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
                height: 6,
                decoration: BoxDecoration(
                  color: l.index <= level.index ? colors[l.index] : p.sf2,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.fill, required this.ink});

  final String text;
  final Color fill, ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(AppRadii.pill)),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.body(13, weight: FontWeight.w900, color: ink),
    ),
  );
}

/// İşlem: büyük, tek satır; dar kartta küçülür.
class _Question extends StatelessWidget {
  const _Question({required this.question, required this.revealed});

  final SprintQuestion question;

  /// Yanlış cevaptan sonra: "?" yerine doğru cevap.
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = question;
    return Semantics(
      container: true,
      liveRegion: true,
      label: context.l10n.sprintQuestionLabel(q),
      child: ExcludeSemantics(
        child: Center(
          child: GamePopIn(
            key: ValueKey(q),
            from: .9,
            duration: const Duration(milliseconds: 200),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${q.a} ${q.op.symbol} ${q.b} = '),
                    TextSpan(
                      text: revealed ? '${q.answer}' : '?',
                      style: TextStyle(color: revealed ? p.successText : p.teal),
                    ),
                  ],
                ),
                maxLines: 1,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                style: AppTypography.number(76, color: p.ink, height: 1.1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 3-2-1: her sayı belirerek gelir ("Hareketi azalt"ta yalnız metin).
class _Countdown extends StatelessWidget {
  const _Countdown({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      container: true,
      liveRegion: true,
      label: '${l.gameSprintGetReady}, $value',
      child: ExcludeSemantics(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.gameSprintGetReady,
                  style: AppTypography.body(15, weight: FontWeight.w900, color: p.mut),
                ),
                GamePopIn(
                  key: ValueKey(value),
                  from: .5,
                  child: Text(
                    '$value',
                    textScaler: TextScaler.noScaling,
                    style: AppTypography.display(88, color: p.teal, height: 1.05),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Duraklatıldı: süre durdu, "Devam et" alt şeritte.
class _Paused extends StatelessWidget {
  const _Paused();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(AppIcons.pause, size: 34, color: p.mut),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              l.gameSprintPaused,
              textAlign: TextAlign.center,
              style: AppTypography.display(24, color: p.ink),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l.gameSprintPausedBody,
            textAlign: TextAlign.center,
            style: AppTypography.body(14, color: p.mut, height: 1.35),
          ),
        ],
      ),
    );
  }
}
