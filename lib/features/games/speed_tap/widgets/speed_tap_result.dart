import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../../widgets/game_reward_note.dart';
import '../speed_tap_format.dart';
import '../view_model/speed_tap_view_model.dart';

/// Sonuç: ortak panel ([GameResultPanel]). Süre (sayarak), hata, en iyi; rekorsa kupa rozeti, "Yeni rekor!" başlığı ve
/// vurgulu rekor şeridi. "Tekrar oyna" yeni turu hemen başlatır. Hedef tuttuysa puan satırı, tutmadıysa (ve puan hâlâ
/// alınabiliyorsa) nedeni. Günlük geri sayım yok.
class SpeedTapResult extends StatelessWidget {
  const SpeedTapResult({super.key, required this.vm, this.game});

  final SpeedTapViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final loc = l.localeName;
    final ms = vm.elapsed.inMilliseconds;
    final time = SpeedTapFormat.millis(ms, loc);
    final previous = vm.previousBest;
    final best = vm.newRecord || previous == null ? ms : previous;
    final caption = switch (previous) {
      null => l.gameTapCaptionFirst,
      final prev when vm.newRecord => l.gameTapCaptionBeat(SpeedTapFormat.millis(prev, loc)),
      final prev when ms ~/ 10 == prev ~/ 10 => l.gameTapCaptionTie,
      final prev => l.gameTapCaptionBehind(SpeedTapFormat.millis((ms ~/ 10 - prev ~/ 10) * 10, loc)),
    };
    final centis = ms ~/ 10;
    return GameResultPanel(
      success: true,
      badgeIcon: vm.newRecord ? AppIcons.trophy : GameIcons.speedTap,
      headline: vm.newRecord ? l.gameTapNewRecord : l.gameTapFinished,
      caption: caption,
      stats: [
        GameStat(
          label: l.gameFrameStatTime,
          value: l.gameTapSeconds(time),
          countTo: centis,
          format: (n) => l.gameTapSeconds(SpeedTapFormat.millis(n * 10, loc)),
        ),
        GameStat(label: l.gameFrameStatMistakes, value: '${vm.mistakes}', countTo: vm.mistakes),
        GameStat(label: l.gameFrameStatBest, value: l.gameTapSeconds(SpeedTapFormat.millis(best, loc))),
      ],
      preview: vm.newRecord ? _RecordRibbon(text: l.gameTapRecordRibbon(time)) : null,
      note: vm.goalMet || earnableNow(game) <= 0 ? null : GameThresholdNote(text: l.gameGoalMissedTap(vm.threshold)),
      next: AppButton(label: l.gameTapPlayAgain, icon: AppIcons.refresh, onPressed: vm.start),
      shareText: l.gameTapShareText(time),
      game: game,
      result: vm.result,
      submitting: vm.submitting,
      submitFailed: vm.submitFailed,
      onRetry: vm.retrySubmit,
    );
  }
}

/// Yeni rekor şeridi: sarı kupa dairesi + "En iyi süren artık 18,42 sn", pembe → sarı yumuşak zemin.
class _RecordRibbon extends StatelessWidget {
  const _RecordRibbon({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GamePopIn(
      delay: const Duration(milliseconds: 180),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 16, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.pinkS, p.yelS]),
          border: Border.all(color: p.cta, width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.cta, shape: BoxShape.circle),
              child: AppIcon(AppIcons.trophy, size: 24, color: p.onCta),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
