import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/where_game_view_model.dart';
import '../where_scoring.dart';
import 'where_map.dart';
import 'where_photo.dart';

/// Uzaklık metni: 1 km altı metre, 10 km altı bir ondalıklı km, üstü tam km.
String whereDistanceText(AppLocalizations l, int meters) {
  if (meters < 1000) return l.gameWhereMeters(Fmt.number(meters));
  final num km = meters < 10000 ? (meters / 100).round() / 10 : (meters / 1000).round();
  return l.gameWhereKilometers(Fmt.number(km));
}

/// "Nasıl oynanır?" adımları: ilk açılışta ve "?" düğmesinde aynı.
List<GameIntroStep> whereIntroSteps(AppLocalizations l) => [
  GameIntroStep(icon: AppIcons.camera, text: l.gameWhereIntro1),
  GameIntroStep(icon: AppIcons.pin, text: l.gameWhereIntro2),
  GameIntroStep(
    icon: AppIcons.trophy,
    text: l.gameWhereIntro3(l.gameWhereMeters(Fmt.number(WhereScoring.perfectMeters)), Fmt.number(WhereScoring.maxPerRound)),
  ),
];

/// Pratik notu: bugünün yerleri zaten görüldü, bu oyun puan getirmez.
class WherePracticeNote extends StatelessWidget {
  const WherePracticeNote({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: p.purS, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            AppIcon(AppIcons.info, size: 18, color: p.purT, strokeWidth: 2.6),
            const SizedBox(width: 10),
            Expanded(
              child: Text(context.l10n.gameWherePracticeNote, style: AppTypography.body(13, weight: FontWeight.w800, color: p.purT, height: 1.3)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tur ilerlemesi: "Tur 2/5" ve tur sayısı kadar nokta. Biten turlar dolar; oynanan tur uzun haptır, cevabı açılınca
/// o da dolar. Değişimler kısa bir geçişle (hareket azaltılınca hemen).
class WhereRoundProgress extends StatelessWidget {
  const WhereRoundProgress({super.key, required this.index, required this.count, required this.revealed});

  final int index, count;

  /// Oynanan turun cevabı açıldı mı?
  final bool revealed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final dur = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260);
    final dot = context.easyMode ? 10.0 : 8.0;
    // Dar ekranda/büyük yazıda noktalar metnin altına iner.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        Text(l.gameWhereRound(index + 1, count), style: AppTypography.number(15, color: p.mut)),
        ExcludeSemantics(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < count; i++)
                AnimatedContainer(
                  duration: dur,
                  curve: Curves.easeOutCubic,
                  width: i == index ? dot * 2.75 : dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: i < index || (i == index && revealed)
                        ? p.primary
                        : i == index
                        ? p.primary.withValues(alpha: .3)
                        : p.line,
                    borderRadius: BorderRadius.circular(dot),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tur sorusu kartı: fotoğraf (dokununca büyür; ad cevaptan sonra) ya da "«ad» nerede?"; varsa ipucu (Kolay Mod'da
/// baştan açık).
class WhereQuestionCard extends StatelessWidget {
  const WhereQuestionCard({super.key, required this.round, required this.hintOpen, required this.onShowHint});

  final WhereRound round;
  final bool hintOpen;
  final VoidCallback onShowHint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final url = round.imageUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    final hint = round.hint;
    final hasHint = hint != null && hint.isNotEmpty;
    final showHint = hasHint && (hintOpen || context.easyMode);
    return GameSurface(
      radius: AppRadii.tile,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasPhoto) WherePhoto(url: url, heroTag: ('where-photo', round)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    hasPhoto ? l.gameWhereQuestionPhoto : l.gameWhereQuestionName(round.title),
                    style: AppTypography.display(hasPhoto ? 19 : 22, color: p.ink, height: 1.2),
                  ),
                ),
                if (hasHint) ...[
                  const SizedBox(height: 6),
                  if (showHint)
                    Semantics(
                      liveRegion: true,
                      child: Text(l.gameWhereHint(hint), style: AppTypography.body(14, color: p.mut, height: 1.35)),
                    )
                  else
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppButton.text(
                        label: l.gameWhereShowHint,
                        icon: AppIcons.info,
                        size: AppButtonSize.small,
                        expand: false,
                        onPressed: onShowHint,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cevaptan sonra turun özeti: yerin adı, tur puanı ve 0'dan sayan uzaklık. Ekran okuyucu yalnız son değeri duyar.
class WhereRoundSummary extends StatelessWidget {
  const WhereRoundSummary({super.key, required this.result});

  final WhereRoundResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = result;
    final bullseye = r.score == WhereScoring.maxPerRound;
    String distance(int meters) {
      final d = l.gameWhereDistance(whereDistanceText(l, meters));
      return bullseye ? '${l.gameWhereBullseye} $d' : d;
    }

    final points = l.gameWherePoints(Fmt.signed(r.score));
    final style = AppTypography.body(14, color: p.mut, height: 1.3);
    return Semantics(
      liveRegion: true,
      container: true,
      label: '${r.round.title}. ${distance(r.meters)}. $points',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              r.round.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.display(18, color: p.ink, height: 1.15),
            ),
            const SizedBox(height: 2),
            // Puan önde (sabit), sayan uzaklık sonda: sayarken genişliği değişen yalnız o. Dar ekranda alt satıra iner.
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(points, style: AppTypography.number(18, color: r.score > 0 ? p.successText : p.mut)),
                GameCountUp(value: r.meters, format: distance, style: style, duration: WhereReveal.countUp),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Sonuç panelindeki tur listesi: sıra, yer · uzaklık, puan. Tam puana yakın tur yeşil, puansız tur soluk.
class WhereRoundList extends StatelessWidget {
  const WhereRoundList({super.key, required this.results});

  final List<WhereRoundResult> results;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.gameWhereRoundsTitle, style: AppTypography.sectionTitle.copyWith(color: p.ink)),
        ),
        for (final (i, r) in results.indexed) ...[
          const SizedBox(height: 8),
          GameSurface(
            radius: AppRadii.md,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            tone: r.score * 4 >= WhereScoring.maxPerRound * 3
                ? GameSurfaceTone.correct
                : r.score == 0
                ? GameSurfaceTone.muted
                : GameSurfaceTone.plain,
            semanticLabel: '${i + 1}. ${l.gameWhereRoundLine(r.round.title, whereDistanceText(l, r.meters))}, '
                '${l.gameWherePoints(Fmt.number(r.score))}',
            child: Row(
              children: [
                Text('${i + 1}', style: AppTypography.number(18, color: p.mut)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.gameWhereRoundLine(r.round.title, whereDistanceText(l, r.meters)),
                    style: AppTypography.body(14, color: p.ink, height: 1.3),
                  ),
                ),
                const SizedBox(width: 8),
                Text(Fmt.number(r.score), style: AppTypography.number(16, color: r.score > 0 ? p.successText : p.mut)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
