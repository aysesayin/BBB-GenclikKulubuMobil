import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../l10n/l10n.dart';
import '../frame/game_surface.dart';
import '../game_cards.dart' show gameTileOf;
import '../game_icons.dart';
import '../game_reward_note.dart';

/// Tur adımının durumu: bitti, sıradaki (ilk bitmemiş), açık (önceki bitti ama sıradaki değil: derin bağlantıyla
/// atlanan adımdan sonrası), kilitli.
enum TourStepState { done, current, open, locked }

/// Günün Turu'nun bir adımı: numara (bitince ✓/✗), oyunun renkli karosu, ad, açıklama ya da sonuç özeti, sıradaki /
/// açık adımda "▶ Oyna", kilitli adımda kilit. Doğru biten ama daha önce çözülmüş içerikte küçük "Tekrar" etiketi
/// ([TourRepeatTag]). Satırın tamamı tek dokunulabilir öğe.
class TourStepRow extends StatelessWidget {
  const TourStepRow({super.key, required this.index, required this.step, required this.state, required this.onTap});

  final int index;
  final TourStep step;
  final TourStepState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final game = Game(id: step.gameId, title: step.gameId, kind: kindOf(step.gameId));
    final name = game.localTitle(l);
    final locked = state == TourStepState.locked;
    final playable = state == TourStepState.current || state == TourStepState.open;
    final detail = step.detail;
    final repeat = state == TourStepState.done && step.success && step.repeat;
    final sub = switch (state) {
      TourStepState.done when step.success => detail ?? l.gameTourStepWon,
      TourStepState.done => detail == null ? l.gameTourStepLost : '${l.gameTourStepLost} · $detail',
      _ => game.localDescription(l),
    };
    final status = switch (state) {
      TourStepState.done => step.success ? l.gameTourStepWon : l.gameTourStepLost,
      TourStepState.locked => l.gameTourStepLocked,
      _ => null,
    };
    final label = [
      l.gameTourStep(index + 1, name),
      ?status,
      if (repeat) l.gameTourRepeatTagLabel,
      if (state == TourStepState.done) ?detail else sub,
    ].join(', ');
    // Büyük yazıda oyun karosu çizilmez: ada yer kalsın.
    final showTile = MediaQuery.textScalerOf(context).scale(10) < 15;
    return GameSurface(
      tone: switch (state) {
        TourStepState.current => GameSurfaceTone.selected,
        TourStepState.locked => GameSurfaceTone.locked,
        _ => GameSurfaceTone.plain,
      },
      radius: 18,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      tapHaptic: false,
      semanticLabel: label,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TourStepMarker(number: index + 1, state: state, success: step.success),
          const SizedBox(width: 10),
          if (showTile) ...[
            Opacity(
              opacity: locked ? .55 : 1,
              child: IconTile(
                icon: GameIcons.of(game.kind),
                color: gameTileOf(p, game.kind),
                size: 36,
                radius: 11,
                iconSize: 19,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UnbrokenText(
                  name,
                  style: AppTypography.body(15, weight: FontWeight.w900, color: locked ? p.mut : p.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    13,
                    height: 1.3,
                    weight: state == TourStepState.done ? FontWeight.w800 : FontWeight.w500,
                    color: state == TourStepState.done ? (step.success ? p.successText : p.errorText) : p.mut,
                  ),
                ),
                if (repeat) ...[const SizedBox(height: 6), TourRepeatTag(label: l.gameTourRepeatTag)],
                if (playable) ...[
                  const SizedBox(height: 10),
                  TourPlayPill(label: l.gameTourPlay, primary: state == TourStepState.current),
                ],
              ],
            ),
          ),
          if (locked) ...[const SizedBox(width: 8), AppIcon(AppIcons.lock, size: 20, color: p.mut)],
        ],
      ),
    );
  }

  /// Turdaki oyunun türü (adımda yalnız kimlik var).
  static GameKind kindOf(String id) => switch (id) {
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
class TourStepMarker extends StatelessWidget {
  const TourStepMarker({super.key, required this.number, required this.state, required this.success});

  final int number;
  final TourStepState state;
  final bool success;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color fill, Color fg, Color? border) = switch (state) {
      TourStepState.done => (success ? p.success : p.error, p.sf, null),
      TourStepState.current => (p.cta, p.onCta, null),
      TourStepState.open => (p.sf, p.ink, p.borderStrong),
      TourStepState.locked => (p.sf, p.mut, p.line),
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
      child: state == TourStepState.done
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

/// Küçük "Tekrar" etiketi (görsel; ekran okuyucu metni adımın etiketinde): yumuşak sarı zeminde tekrar ikonu ve yazı.
/// Kolay Modda ikon yok.
class TourRepeatTag extends StatelessWidget {
  const TourRepeatTag({super.key, required this.label});

  final String label;

  /// Tekrar ikonu (iki yönlü döngü oku; hafta şeridi ve puan satırı da kullanır).
  static const icon = 'M17 2l4 4-4 4M3 11V9a4 4 0 0 1 4-4h14M7 22l-4-4 4-4M21 13v2a4 4 0 0 1-4 4H3';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: p.warningSoft, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!easy) ...[AppIcon(icon, size: 13, color: p.warningText, strokeWidth: 2.6), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.warningText, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}

/// "▶ Oyna" hapı (görsel; dokunuş adımın tamamında).
class TourPlayPill extends StatelessWidget {
  const TourPlayPill({super.key, required this.label, required this.primary});

  final String label;

  /// Sıradaki adım: dolu CTA; açık ama sıradaki olmayan adım: çerçeveli.
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = primary ? p.onCta : p.ink;
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: primary ? p.cta : null,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: primary ? null : Border.all(color: p.borderStrong, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(_play, size: 14, color: fg, fill: fg, strokeWidth: 1),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(14, weight: FontWeight.w900, color: fg),
            ),
          ),
        ],
      ),
    );
  }

  static const _play = 'M7 4.5v15l12-7.5z';
}
