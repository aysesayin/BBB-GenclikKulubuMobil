import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/repositories/daily_tour_store.dart';
import '../../../l10n/l10n.dart';
import 'game_reward_note.dart';
import 'hub/tour_step_row.dart';

/// Günün Turu kartı (Oyunlar sayfasının vitrini): marka gradyanı üstünde başlık, gün, "1/3" ilerleme halkası ve
/// numaralı adımlar — biten (✓/✗ + özet), sıradaki (▶ Oyna), kilitli (kilit). Tur bitince özet kartı olur: adımlar
/// ✓/✗ ve özetle, tek Paylaş düğmesi. Tur puan vermez: kartta puan sözü yok.
class DailyTourCard extends StatelessWidget {
  const DailyTourCard({super.key, required this.tour, required this.onOpen, required this.onLocked, required this.onShare});

  final DailyTour tour;

  /// Açık (sıradaki ya da biten) adımın oyununu aç.
  final ValueChanged<String> onOpen;

  /// Kilitli adıma dokunuldu ([index] adımın sırası).
  final ValueChanged<int> onLocked;

  /// Tamamlanan turu paylaş.
  final VoidCallback onShare;

  /// Oyunun kimliğinden yerelleştirilmiş adı.
  static String nameOf(AppLocalizations l, String gameId) => Game(id: gameId, title: gameId).localTitle(l);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final total = tour.steps.length;
    final complete = tour.complete;
    final current = tour.currentIndex;
    // Kolay Modda süs yok (sağlayıcısız testte normal görünüm).
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    final radius = BorderRadius.circular(AppRadii.card);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: p.heroGradient, borderRadius: radius, boxShadow: p.cardShadow),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            if (!easy) Positioned(top: -30, right: -40, child: SvgArt(_decor(p), width: 200, height: 160)),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Head(tour: tour),
                  const SizedBox(height: 10),
                  Text(
                    complete ? l.gameTourDoneBody : l.gameTourHint,
                    style: AppTypography.body(13.5, height: 1.35, color: p.ink),
                  ),
                  const SizedBox(height: 14),
                  for (var i = 0; i < total; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    TourStepRow(
                      index: i,
                      step: tour.steps[i],
                      state: tour.steps[i].finished
                          ? TourStepState.done
                          : tour.isLocked(i)
                          ? TourStepState.locked
                          : i == current
                          ? TourStepState.current
                          : TourStepState.open,
                      onTap: () => tour.isLocked(i) ? onLocked(i) : onOpen(tour.steps[i].gameId),
                    ),
                  ],
                  if (complete) ...[
                    const SizedBox(height: 16),
                    AppButton(label: l.commonShare, icon: AppIcons.share, size: AppButtonSize.medium, onPressed: onShare),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Sağ üst süsü: yumuşak halkalar ve parıltı (yalnız `paper`, saydam).
  static String _decor(AppPalette p) {
    final w = p.paper.hex;
    return '<svg viewBox="0 0 200 160"><circle cx="150" cy="40" r="72" fill="$w" fill-opacity=".14"/>'
        '<circle cx="150" cy="40" r="46" fill="$w" fill-opacity=".12"/>'
        '<path d="M42 28l3 7 7 3-7 3-3 7-3-7-7-3 7-3z" fill="$w" fill-opacity=".85"/>'
        '<circle cx="196" cy="150" r="3.5" fill="$w" fill-opacity=".6"/></svg>';
  }
}

/// Başlık (ekran okuyucuda başlık), gün ve ilerleme halkası.
class _Head extends StatelessWidget {
  const _Head({required this.tour});

  final DailyTour tour;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final done = tour.doneCount;
    final total = tour.steps.length;
    final complete = tour.complete;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: UnbrokenText(
                  complete ? l.gameTourDoneTitle : l.gameTourTitle,
                  style: AppTypography.display(27, height: 1.05, color: p.ink),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  AppIcon(complete ? AppIcons.trophy : AppIcons.calendar, size: 15, color: p.ink, strokeWidth: 2.4),
                  const SizedBox(width: 6),
                  Flexible(
                    child: UnbrokenText(
                      Fmt.dayMonth(tour.date, l.localeName),
                      style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        // Halka zeminde ≥ 3:1 (ink dolgu); sayı opak diskte, süsün üstünde de okunur.
        ProgressRing(
          value: total == 0 ? 0 : done / total,
          color: p.ink,
          track: p.ink.withValues(alpha: .18),
          size: 64,
          stroke: 6,
          semanticsLabel: l.gameTourTitle,
          semanticsValue: l.gameTourProgressLabel(done, total),
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.sf, shape: BoxShape.circle),
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text('$done/$total', maxLines: 1, style: AppTypography.number(16, color: p.ink)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
