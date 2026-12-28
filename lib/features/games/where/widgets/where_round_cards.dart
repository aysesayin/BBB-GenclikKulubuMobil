import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/where_game_view_model.dart';
import '../where_scoring.dart';
import 'where_map.dart';
import 'where_tier.dart';

/// Uzaklık metni: 1 km altı metre, 10 km altı bir ondalıklı km, üstü tam km.
String whereDistanceText(AppLocalizations l, int meters) {
  if (meters < 1000) return l.gameWhereMeters(Fmt.number(meters));
  final num km = meters < 10000 ? (meters / 100).round() / 10 : (meters / 1000).round();
  return l.gameWhereKilometers(Fmt.number(km));
}

/// Cevaptan sonra turun sonuç kartı: derece rozeti (ikon), derece sözü ("Çok yakın!") ve yerin adı; altında büyük tur
/// puanı ve 0'dan sayan uzaklık, en altta puan çubuğu (1.000 üzerinden). Ekran okuyucu yalnız son değeri duyar.
class WhereRoundSummary extends StatelessWidget {
  const WhereRoundSummary({super.key, required this.result});

  final WhereRoundResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = result;
    final tier = WhereTier.of(r.score);
    String distance(int meters) => l.gameWhereDistance(whereDistanceText(l, meters));
    final points = l.gameWherePoints(Fmt.signed(r.score));
    return Semantics(
      liveRegion: true,
      container: true,
      label: '${tier.label(l)} ${r.round.title}. ${distance(r.meters)}. $points',
      child: ExcludeSemantics(
        child: GameSurface(
          radius: AppRadii.lg,
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 14, 12),
          borderColor: tier.bar(p).withValues(alpha: .6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _TierBadge(tier: tier, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tier.label(l),
                          style: AppTypography.body(13, weight: FontWeight.w900, color: tier.text(p)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          r.round.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.display(18, color: p.ink, height: 1.15),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Puan önde (sabit), sayan uzaklık sonda: sayarken genişliği değişen yalnız o. Dar ekranda alt satıra iner.
              Wrap(
                spacing: 12,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: Fmt.signed(r.score),
                          style: AppTypography.number(24, color: tier.text(p)),
                        ),
                        TextSpan(
                          text: ' ${l.gameWherePointsUnit}',
                          style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: GameCountUp(
                      value: r.meters,
                      format: distance,
                      style: AppTypography.body(14, color: p.mut, height: 1.3),
                      duration: WhereReveal.countUp,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              AppProgressBar(value: r.score / WhereScoring.maxPerRound, color: tier.bar(p), height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

/// Derece rozeti: yumuşak zemin, renkli çerçeve, ortada derecenin ikonu.
class _TierBadge extends StatelessWidget {
  const _TierBadge({required this.tier, required this.size});

  final WhereTier tier;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tier.soft(p),
        shape: BoxShape.circle,
        border: Border.all(color: tier.bar(p), width: 2),
      ),
      child: AppIcon(tier.icon, size: size * .46, color: tier.text(p), strokeWidth: 2.4),
    );
  }
}

/// Sonuç panelindeki tur listesi: sıra rozeti, yer · uzaklık, derece ikonu ve puan. Tam puana yakın tur yeşil, puansız
/// tur soluk.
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
        for (final (i, r) in results.indexed) ...[const SizedBox(height: 8), _RoundRow(index: i, result: r)],
      ],
    );
  }
}

class _RoundRow extends StatelessWidget {
  const _RoundRow({required this.index, required this.result});

  final int index;
  final WhereRoundResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = result;
    final tier = WhereTier.of(r.score);
    final distance = whereDistanceText(l, r.meters);
    final line = l.gameWhereRoundLine(r.round.title, distance);
    return GameSurface(
      radius: AppRadii.md,
      padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 14, 10),
      tone: switch (tier) {
        WhereTier.perfect || WhereTier.close => GameSurfaceTone.correct,
        WhereTier.far => GameSurfaceTone.muted,
        WhereTier.near => GameSurfaceTone.plain,
      },
      semanticLabel: '${index + 1}. $line, ${l.gameWherePoints(Fmt.number(r.score))}',
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.sf,
              shape: BoxShape.circle,
              border: Border.all(color: tier.bar(p), width: 2),
            ),
            child: Text('${index + 1}', style: AppTypography.number(15, color: p.ink)),
          ),
          const SizedBox(width: 12),
          Expanded(
            // "Yer · uzaklık": yerin adı kalın, kalanı soluk (satırın kendisi çeviriden).
            child: Text.rich(
              TextSpan(
                children: [
                  if (line.startsWith(r.round.title)) ...[
                    TextSpan(
                      text: r.round.title,
                      style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
                    ),
                    TextSpan(text: line.substring(r.round.title.length)),
                  ] else
                    TextSpan(text: line),
                ],
              ),
              style: AppTypography.body(14, color: p.mut, height: 1.3),
            ),
          ),
          const SizedBox(width: 8),
          AppIcon(tier.icon, size: 16, color: tier.text(p), strokeWidth: 2.4),
          const SizedBox(width: 6),
          Text(Fmt.number(r.score), style: AppTypography.number(16, color: tier.text(p))),
        ],
      ),
    );
  }
}
