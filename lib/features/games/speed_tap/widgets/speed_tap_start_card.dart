import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../data/game_records.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_icons.dart';
import '../speed_tap_format.dart';

/// Başlangıç ekranı: şimşek motifli büyük kart (başlık + kısa anlatım), altında bugünün puan hedefi ([goal]),
/// "En iyi" ve "Oynama" kutuları. Son tur
/// uygulamadan çıkıldığı için iptal olduysa sarı uyarı satırı. "Başla" düğmesi alt şerittedir.
class SpeedTapStartCard extends StatelessWidget {
  const SpeedTapStartCard({super.key, required this.record, this.interrupted = false, this.goal});

  final GameRecord? record;
  final bool interrupted;

  /// Puan hedefi satırı ([GameGoalLine]); puan bugün alındıysa ya da oyun puansızsa null.
  final Widget? goal;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = record;
    final best = r == null ? null : SpeedTapFormat.millis(r.best, l.localeName);
    final plays = r?.plays ?? 0;
    final stats = [
      _StatBox(
        icon: AppIcons.trophy,
        tint: p.yelS,
        value: best == null ? l.gameTapNoRecord : l.gameTapSeconds(best),
        label: l.gameFrameStatBest,
        semanticLabel: best == null ? l.gameTapNoRecord : l.gameTapBest(best),
        big: best != null,
      ),
      _StatBox(
        icon: AppIcons.game,
        tint: p.tealS,
        value: '$plays',
        label: l.gameTapPlaysLabel,
        semanticLabel: l.gameTapPlays(plays),
      ),
    ];
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 3.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _HeroCard(),
        const SizedBox(height: 14),
        if (goal case final goal?) ...[goal, const SizedBox(height: 14)],
        LayoutBuilder(
          builder: (context, c) => c.maxWidth / 2 < 150 * scale
              ? Column(children: [stats[0], const SizedBox(height: 12), stats[1]])
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: stats[0]),
                      const SizedBox(width: 12),
                      Expanded(child: stats[1]),
                    ],
                  ),
                ),
        ),
        if (interrupted) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: p.warningSoft, borderRadius: BorderRadius.circular(AppRadii.md)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(AppIcons.info, size: 20, color: p.warningText),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(l.gameTapInterrupted, style: AppTypography.body(14, color: p.warningText, height: 1.35)),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Yumuşak pembe → sarı geçişli kart (oyunun liste rengiyle aynı aile): solda sarı daire içinde şimşek, sağda küçük örnek ızgara (1 ve 2 bitti, 3
/// sıradaki). Altında başlık ve anlatım.
class _HeroCard extends StatelessWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.pinkS, p.yelS]),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                Container(
                  width: 88,
                  height: 88,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.cta,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: p.ctaShadow.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: AppIcon(GameIcons.speedTap, size: 46, color: p.onCta, fill: p.onCta, strokeWidth: 1.6),
                ),
                const SizedBox(width: 16),
                const Expanded(child: _MiniGrid()),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text(l.gameTapStartTitle, style: AppTypography.display(28, color: p.ink)),
          ),
          const SizedBox(height: 6),
          Text(l.gameTapStartBody, style: AppTypography.body(15, color: p.ink, height: 1.4)),
        ],
      ),
    );
  }
}

/// Süs: 2×3 küçük karo; 1 ve 2 bitti (✓), 3 sıradaki (seçili çerçeve).
class _MiniGrid extends StatelessWidget {
  const _MiniGrid();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget tile(int n) {
      final done = n < 3;
      return SizedBox.square(
        dimension: 36,
        child: GameSurface(
          radius: 10,
          tone: done ? GameSurfaceTone.locked : GameSurfaceTone.plain,
          selected: n == 3,
          child: Stack(
            children: [
              Center(
                child: Text('$n', textScaler: TextScaler.noScaling, style: AppTypography.number(16, height: 1)),
              ),
              if (done)
                PositionedDirectional(
                  top: 3,
                  end: 3,
                  child: AppIcon(AppIcons.check, size: 10, color: p.success, strokeWidth: 3),
                ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        children: [
          for (final n in const [4, 1, 6, 3, 5, 2]) tile(n),
        ],
      ),
    );
  }
}

/// İkonlu küçük istatistik kutusu: değer ve etiket; ekran okuyucu tek cümle okur.
class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.icon,
    required this.tint,
    required this.value,
    required this.label,
    required this.semanticLabel,
    this.big = true,
  });

  final String icon;
  final Color tint;
  final String value, label, semanticLabel;

  /// false → değer bir cümle ("Henüz rekor yok"): sayı boyutunda değil, gövde yazısıyla.
  final bool big;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: GameSurface(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(AppRadii.sm)),
              child: AppIcon(icon, size: 22, color: p.ink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: big
                        ? AppTypography.number(22, color: p.ink, height: 1.15)
                        : AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(label, style: AppTypography.body(13, color: p.mut)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
