import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/sprint_question.dart';
import '../view_model/math_sprint_view_model.dart';
import 'sprint_texts.dart';

/// "×" ve "÷" çizgi ikonları (24×24; artı / eksi AppIcons'ta).
abstract final class SprintIcons {
  static const times = 'M6.5 6.5l11 11M17.5 6.5l-11 11';
  static const divide = 'M5 12h14M12 6.5h.01M12 17.5h.01';
}

/// Başlangıç ekranı: koyu "arcade" kartı (artı / çarpı motifi, başlık, rekor, kurallar), bugünün puan hedefi ([goal]) ve seviye
/// basamakları.
/// "Başla" düğmesi çerçevenin alt şeridinde.
class SprintStartCard extends StatelessWidget {
  const SprintStartCard({super.key, required this.record, this.goal});

  /// Kayıtlı rekor (doğru sayısı); yoksa null.
  final int? record;

  /// Puan hedefi satırı ([GameGoalLine]); puan bugün alındıysa ya da oyun puansızsa null.
  final Widget? goal;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GamePopIn(from: .96, child: _Hero(record: record)),
      if (goal case final goal?) ...[const SizedBox(height: AppSpacing.sm), goal],
      const SizedBox(height: AppSpacing.md),
      const GamePopIn(delay: Duration(milliseconds: 80), from: .96, child: _Levels()),
    ],
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.record});

  final int? record;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Açık temada gece zemini, koyu temada yüzey (gece zemini koyu temada arka planla aynı).
    final bg = p.isDark ? p.sf : p.night;
    final best = record;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.card),
        boxShadow: p.cardShadow,
        border: p.isDark ? Border.all(color: p.line) : null,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: _Motif()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(l.gameSprintReadyTitle, style: AppTypography.display(30, color: p.onNight)),
                ),
                const SizedBox(height: 6),
                Text(l.gameSprintReadyBody, style: AppTypography.body(15, color: p.onNight, height: 1.4)),
                const SizedBox(height: AppSpacing.md),
                _Pill(
                  icon: AppIcons.trophy,
                  text: best == null ? l.gameSprintNoRecord : l.gameSprintRecord(best),
                  fill: best == null ? p.onNight.withValues(alpha: .12) : p.cta,
                  ink: best == null ? p.onNight : p.onCta,
                  size: 15,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (icon, text) in [
                      (AppIcons.clock, l.gameSprintRuleTime(MathSprintViewModel.defaultRunLength.inSeconds)),
                      (AppIcons.check, l.gameSprintRuleCorrect),
                      (AppIcons.close, l.gameSprintRuleWrong(MathSprintViewModel.penalty.inSeconds)),
                    ])
                      _Pill(
                        icon: icon,
                        text: text,
                        fill: p.onNight.withValues(alpha: .1),
                        ink: p.onNight,
                        iconColor: p.glow,
                        size: 13,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartın sağında soluk, renkli işlem işaretleri (süs; ekran okuyucu atlar).
class _Motif extends StatelessWidget {
  const _Motif();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget mark(String icon, Color c, double size) =>
        AppIcon(icon, size: size, color: c.withValues(alpha: .32), strokeWidth: 3);
    return ExcludeSemantics(
      child: Stack(
        children: [
          PositionedDirectional(top: -6, end: 18, child: mark(AppIcons.plus, p.tile1, 74)),
          PositionedDirectional(top: 58, end: -14, child: mark(SprintIcons.times, p.glow, 66)),
          PositionedDirectional(top: 4, end: 104, child: mark(SprintIcons.divide, p.tile6, 40)),
          PositionedDirectional(bottom: -10, end: 46, child: mark(AppIcons.minus, p.tile2, 58)),
        ],
      ),
    );
  }
}

/// Yuvarlak köşeli küçük etiket: ikon + metin.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.text,
    required this.fill,
    required this.ink,
    this.iconColor,
    required this.size,
  });

  final String icon, text;
  final Color fill, ink;
  final Color? iconColor;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 32),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(AppRadii.pill)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: size + 3, color: iconColor ?? ink, strokeWidth: 2.4),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: AppTypography.body(size, weight: FontWeight.w900, color: ink),
          ),
        ),
      ],
    ),
  );
}

/// Seviye basamakları: 1 Toplama, çıkarma → 5 Karışık (her [SprintLevel.perLevel] doğruda bir üste).
class _Levels extends StatelessWidget {
  const _Levels();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final tiles = [p.tile4, p.tile5, p.tile6, p.tile2, p.tile1];
    return GameSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      radius: AppRadii.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              context.upper(l.gameSprintLevelsTitle),
              style: AppTypography.body(12, weight: FontWeight.w900, color: p.mut),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final level in SprintLevel.values)
                Semantics(
                  label: '${l.gameSprintLevel(level.number)}: ${l.sprintLevelName(level)}',
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 12, 4),
                    decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.pill)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: tiles[level.index], shape: BoxShape.circle),
                          child: Text(
                            '${level.number}',
                            textScaler: TextScaler.noScaling,
                            style: AppTypography.number(13, color: p.onTile),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            l.sprintLevelName(level),
                            style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
