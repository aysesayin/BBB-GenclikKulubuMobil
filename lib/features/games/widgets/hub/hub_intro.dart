import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../l10n/l10n.dart';
import 'hub_sections.dart';

/// Sayfa başlığının altı: kısa alt başlık ve kişisel özet şeridi. Şeritte yalnız cihazda olan veri var (tur
/// ilerlemesi, bugün oynanan oyun, rekor sayısı); olmayan çip çizilmez, hiç veri yoksa yalnız alt başlık kalır.
class GameHubIntro extends StatelessWidget {
  const GameHubIntro({super.key, required this.stats, this.tour});

  final GameHubStats stats;
  final DailyTour? tour;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final t = tour;
    final chips = [
      if (t != null)
        _StatChip(
          icon: t.complete ? AppIcons.check : AppIcons.map,
          tint: t.complete ? p.success : p.tile2,
          text: l.gameHubTourChip(t.doneCount, t.steps.length),
          label: '${l.gameTourTitle}: ${l.gameTourProgressLabel(t.doneCount, t.steps.length)}',
        ),
      if (stats.playedToday > 0)
        _StatChip(
          icon: AppIcons.flame,
          tint: p.cta,
          text: l.gameHubTodayChip(stats.playedToday),
          label: l.gameHubTodayLabel(stats.playedToday),
        ),
      if (stats.records > 0)
        _StatChip(
          icon: AppIcons.trophy,
          tint: p.tile6,
          text: l.gameHubRecordsChip(stats.records),
          label: l.gameHubRecordsLabel(stats.records),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.gameHubSubtitle, style: AppTypography.body(14, height: 1.35, color: p.mut)),
          if (chips.isNotEmpty) ...[const SizedBox(height: 12), Wrap(spacing: 6, runSpacing: 6, children: chips)],
        ],
      ),
    );
  }
}

/// Özet çipi: renkli diskte ikon + kalın metin; ekran okuyucu tam cümleyi okur.
class _StatChip extends StatelessWidget {
  const _StatChip({required this.icon, required this.tint, required this.text, required this.label});

  final String icon;

  /// İkon diskinin rengi (açık ton; ikon `onTile`).
  final Color tint;
  final String text;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsetsDirectional.fromSTEB(4, 3, 11, 3),
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: p.line),
          boxShadow: [BoxShadow(color: p.shadowColor, blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: AppIcon(icon, size: 13, color: p.onTile, strokeWidth: 2.6),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: AppTypography.body(12.5, weight: FontWeight.w900, color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
