import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/repositories/daily_tour_store.dart';
import '../../../l10n/l10n.dart';
import 'frame/game_surface.dart';
import 'game_icons.dart';
import 'game_reward_note.dart';

/// Günün Turu kartı (Oyunlar sayfasının başı): gün, "1/3" ilerleme çubuğu ve numaralı adımlar — biten (✓/✗ + özet),
/// sıradaki (▶ Oyna), kilitli (kilit). Tur bitince özet kartı olur: adımlar ✓/✗ ve özetle, tek Paylaş düğmesi.
/// Tur puan vermez: kartta puan sözü yok.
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
    final done = tour.doneCount;
    final total = tour.steps.length;
    final complete = tour.complete;
    final current = tour.currentIndex;
    return GameSurface(
      radius: AppRadii.card,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: IconTile(
                  icon: complete ? AppIcons.trophy : AppIcons.map,
                  color: complete ? p.tile2 : p.tile6,
                  size: 44,
                  radius: 14,
                  iconSize: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: UnbrokenText(
                        complete ? l.gameTourDoneTitle : l.gameTourTitle,
                        style: AppTypography.display(22, height: 1.1, color: p.ink),
                      ),
                    ),
                    const SizedBox(height: 2),
                    UnbrokenText(
                      Fmt.dayMonth(tour.date, l.localeName),
                      style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppProgressBar(
                  value: total == 0 ? 0 : done / total,
                  height: 8,
                  color: complete ? p.success : p.primary,
                  semanticsValue: l.gameTourProgressLabel(done, total),
                ),
              ),
              const SizedBox(width: 10),
              ExcludeSemantics(child: Text('$done/$total', style: AppTypography.number(15, color: p.ink))),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            complete ? l.gameTourDoneBody : l.gameTourHint,
            style: AppTypography.body(13, height: 1.3, color: p.mut),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < total; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _StepRow(
              index: i,
              step: tour.steps[i],
              state: tour.steps[i].finished
                  ? _StepState.done
                  : tour.isLocked(i)
                  ? _StepState.locked
                  : i == current
                  ? _StepState.current
                  : _StepState.open,
              onTap: () => tour.isLocked(i) ? onLocked(i) : onOpen(tour.steps[i].gameId),
            ),
          ],
          if (complete) ...[
            const SizedBox(height: 16),
            AppButton(label: l.commonShare, icon: AppIcons.share, size: AppButtonSize.medium, onPressed: onShare),
          ],
        ],
      ),
    );
  }
}

/// Adımın durumu: bitti, sıradaki (ilk bitmemiş), açık (önceki bitti ama sıradaki değil: derin bağlantıyla atlanan
/// adımdan sonrası), kilitli.
enum _StepState { done, current, open, locked }

class _StepRow extends StatelessWidget {
  const _StepRow({required this.index, required this.step, required this.state, required this.onTap});

  final int index;
  final TourStep step;
  final _StepState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final game = Game(id: step.gameId, title: step.gameId);
    final name = game.localTitle(l);
    final locked = state == _StepState.locked;
    final playable = state == _StepState.current || state == _StepState.open;
    final detail = step.detail;
    final sub = switch (state) {
      _StepState.done when step.success => detail ?? l.gameTourStepWon,
      _StepState.done => detail == null ? l.gameTourStepLost : '${l.gameTourStepLost} · $detail',
      _ => game.localDescription(l),
    };
    final status = switch (state) {
      _StepState.done => step.success ? l.gameTourStepWon : l.gameTourStepLost,
      _StepState.locked => l.gameTourStepLocked,
      _ => null,
    };
    final label = [
      l.gameTourStep(index + 1, name),
      ?status,
      if (state == _StepState.done) ?detail else sub,
    ].join(', ');
    return GameSurface(
      tone: switch (state) {
        _StepState.current => GameSurfaceTone.selected,
        _StepState.locked => GameSurfaceTone.locked,
        _ => GameSurfaceTone.plain,
      },
      radius: 16,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      onTap: onTap,
      tapHaptic: false,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Marker(number: index + 1, state: state, success: step.success),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Ad iki satıra inse de ikon ilk satırın hizasında kalır.
                      SizedBox(
                        height: MediaQuery.textScalerOf(context).scale(15) * 1.35,
                        child: Center(
                          child: AppIcon(GameIcons.of(_kindOf(step.gameId)), size: 18, color: locked ? p.mut : p.ink, strokeWidth: 2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: UnbrokenText(name, style: AppTypography.body(15, weight: FontWeight.w900, color: locked ? p.mut : p.ink)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(
                      13,
                      height: 1.3,
                      weight: state == _StepState.done ? FontWeight.w800 : FontWeight.w500,
                      color: state == _StepState.done ? (step.success ? p.successText : p.errorText) : p.mut,
                    ),
                  ),
                  if (playable) ...[const SizedBox(height: 10), _PlayPill(label: l.gameTourPlay, primary: state == _StepState.current)],
                ],
              ),
            ),
            if (locked) ...[const SizedBox(width: 8), AppIcon(AppIcons.lock, size: 20, color: p.mut)],
          ],
        ),
      ),
    );
  }

  static GameKind _kindOf(String id) => switch (id) {
    GameIds.dailyWord => GameKind.dailyWord,
    GameIds.whereIsIt => GameKind.whereIsIt,
    GameIds.puzzle => GameKind.puzzle,
    GameIds.groups => GameKind.groups,
    GameIds.older => GameKind.older,
    GameIds.wordSearch => GameKind.wordSearch,
    GameIds.target => GameKind.target,
    GameIds.sudoku => GameKind.sudoku,
    _ => GameKind.other,
  };
}

/// Adım numarası; biten adımda ✓ (kazandı) ya da ✗ (kaybetti).
class _Marker extends StatelessWidget {
  const _Marker({required this.number, required this.state, required this.success});

  final int number;
  final _StepState state;
  final bool success;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color fill, Color fg, Color? border) = switch (state) {
      _StepState.done => (success ? p.success : p.error, p.sf, null),
      _StepState.current => (p.cta, p.onCta, null),
      _StepState.open => (p.sf, p.ink, p.line),
      _StepState.locked => (p.sf, p.mut, p.line),
    };
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: border == null ? null : Border.all(color: border, width: 1.5),
      ),
      child: state == _StepState.done
          ? AppIcon(success ? AppIcons.check : AppIcons.close, size: 16, color: fg, strokeWidth: 3)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text('$number', maxLines: 1, style: AppTypography.number(15, color: fg)),
              ),
            ),
    );
  }
}

/// "▶ Oyna" hapı (görsel; dokunuş adımın tamamında).
class _PlayPill extends StatelessWidget {
  const _PlayPill({required this.label, required this.primary});

  final String label;

  /// Sıradaki adım: dolu CTA; açık ama sıradaki olmayan adım: çerçeveli.
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = primary ? p.onCta : p.ink;
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: primary ? p.cta : null,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: primary ? null : Border.all(color: p.line, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(_play, size: 14, color: fg, fill: fg, strokeWidth: 1),
          const SizedBox(width: 6),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(14, weight: FontWeight.w900, color: fg))),
        ],
      ),
    );
  }

  static const _play = 'M7 4.5v15l12-7.5z';
}
