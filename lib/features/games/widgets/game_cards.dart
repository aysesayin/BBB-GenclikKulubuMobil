import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../l10n/l10n.dart';
import '../../buan/tasks/widgets/task_dates.dart';
import 'frame/game_surface.dart';
import 'game_icons.dart';
import 'game_reward_note.dart';

/// Haftalık turnuva kartı (chip zemin, mor blob + kupa).
class TournamentCard extends StatelessWidget {
  const TournamentCard({super.key, required this.tournament, required this.onTap});

  final Tournament tournament;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final t = tournament;
    final fg = p.onChip;
    final sub = '${l.gameTournamentPrize(t.winnerCount, Fmt.number(t.totalPrize))} · ${l.daysLeft(daysUntil(t.endsAt))}';
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(28),
      // Koyu (chip) zemin: örtü açık renkte ki basış görünsün.
      overlayColor: p.onChip,
      child: Material(
        color: p.chip,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              right: -40,
              top: -30,
              child: SvgArt(
                '<svg viewBox="0 0 220 200"><path d="M120 10c55 0 95 40 90 95s-45 90-100 90S10 150 18 95 65 10 120 10z" fill="${p.buanFill.hex}"/>'
                '<path d="${GameIcons.trophyArt}" stroke="${p.cta.hex}" stroke-width="8" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>',
                width: 220,
                height: 200,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TagBadge(label: context.upper(l.gameTournamentTag), background: p.cta, foreground: p.onCta, fontSize: 11),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(t.title, style: AppTypography.display(26, height: 1.05, color: fg)),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      sub,
                      style: AppTypography.body(13, weight: FontWeight.w800, color: fg.withValues(alpha: .9)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                      children: [
                        Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: p.glow, borderRadius: BorderRadius.circular(22)),
                          child: Text(
                            l.gameTournamentJoin,
                            style: AppTypography.body(15, weight: FontWeight.w900, color: p.onTile),
                          ),
                        ),
                        if (t.rank case final rank?) ...[
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              l.gameTournamentRank(Fmt.number(rank), Fmt.number(t.participants)),
                              style: AppTypography.body(13, weight: FontWeight.w800, color: fg.withValues(alpha: .9)),
                            ),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hak bittiyse yenileneceği an: bugünse saat ("Yeni hak: 00:00"), değilse "yarın" / "N gün sonra". Puansız ya da
/// sınırsız oyunda, hak varken ya da an geçmişse (liste eski, yenilenince düzelir) null.
String? gameNextPlayText(AppLocalizations l, Game g, {DateTime? now}) {
  final at = g.nextAvailableAt;
  if (at == null || g.reward <= 0 || g.playsPerDay == null || g.playsLeft > 0) return null;
  final n = now ?? DateTime.now();
  if (!at.isAfter(n)) return null;
  final days = daysUntil(at, n);
  return days == 0 ? l.gameNextAt(Fmt.time(at.toLocal(), l.localeName)) : l.gameNextInDays(days);
}

/// Oyunun ikon karosu rengi: her oyunun kendi rengi (liste her gün değişse de oyun aynı renkte kalır).
Color gameTileOf(AppPalette p, GameKind kind) => switch (kind) {
  GameKind.dailyWord => p.tile6,
  GameKind.whereIsIt => p.tile2,
  GameKind.puzzle => p.tile4,
  GameKind.groups => p.tile5,
  GameKind.older => p.tile3,
  GameKind.memory => p.tile1,
  GameKind.wordSearch => p.tile5,
  GameKind.target => p.tile6,
  GameKind.sudoku => p.tile4,
  GameKind.speedTap => p.tile1,
  GameKind.mathSprint => p.tile2,
  GameKind.quiz || GameKind.other => p.sf2,
};

/// Oyun kartı ("Diğer oyunlar"): ikon karosu, ad, kısa açıklama; puanlı oyunda ödül ve hak (bittiyse yenilenme anı);
/// bugün bitirilen günlük oyunda "Bugün oynandı ✓". Eğim ve sticker görünümü yok: ince çerçeve, yumuşak gölge.
class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, required this.tile, required this.onTap, this.playedToday = false});

  final Game game;

  /// İkon karosunun rengi.
  final Color tile;
  final VoidCallback onTap;

  /// Günlük oyun bugün bitirildi (Günün Turu kaydından).
  final bool playedToday;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final plays = game.reward <= 0
        ? null
        : game.playsPerDay == null
        ? l.gameUnlimited
        : l.gamePlaysLeft(game.playsLeft, game.playsPerDay!, game.period.name);
    final next = gameNextPlayText(l, game);
    final meta = AppTypography.body(12, weight: FontWeight.w800, color: p.mut);
    return GameSurface(
      radius: AppRadii.lg,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      tapHaptic: false,
      semanticLabel: l.gamePlay(game.localTitle(l)),
      child: Row(
        children: [
          ExcludeSemantics(
            child: IconTile(icon: GameIcons.of(game.kind), color: tile, size: 52, radius: 16, iconSize: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Dar ekranda / büyük yazıda sözcükler harf ortasından bölünmez; gerekirse yazı biraz küçülür.
                UnbrokenText(game.localTitle(l), style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink)),
                const SizedBox(height: 2),
                Text(
                  game.localDescription(l),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(13, height: 1.3, color: p.mut),
                ),
                if (playedToday || plays != null || next != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (playedToday) _PlayedToday(label: l.gamePlayedToday),
                      // Wrap çocuğa tüm genişliği verir: rozet içeriği kadar kalsın diye satırda.
                      if (game.reward > 0)
                        Row(mainAxisSize: MainAxisSize.min, children: [BuanPointsBadge(points: game.reward, minWidth: 52, height: 22, fontSize: 12)]),
                      if (plays != null) UnbrokenText(plays, style: meta),
                      if (next != null) UnbrokenText(next, style: meta),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          ExcludeSemantics(child: AppIcon(AppIcons.chevronRight, size: 20, color: p.mut)),
        ],
      ),
    );
  }
}

/// "✓ Bugün oynandı" rozeti.
class _PlayedToday extends StatelessWidget {
  const _PlayedToday({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: p.successSoft, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: AppIcon(AppIcons.check, size: 14, color: p.successText, strokeWidth: 3)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label, style: AppTypography.body(12, weight: FontWeight.w800, color: p.successText)),
          ),
        ],
      ),
    );
  }
}
