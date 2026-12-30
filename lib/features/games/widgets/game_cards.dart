import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../l10n/l10n.dart';
import '../../buan/tasks/widgets/task_dates.dart';
import '../data/game_records.dart';
import 'frame/game_surface.dart';
import 'game_icons.dart';
import 'game_reward_note.dart';
import 'hub/game_card_bodies.dart';
import 'hub/game_card_info.dart';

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
                    // Büyük yazıda sözcük ortasından bölünmez ("Tur|nuvası"); gerekirse yazı küçülür.
                    child: UnbrokenText(t.title, style: AppTypography.display(26, height: 1.05, color: fg)),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      sub,
                      style: AppTypography.body(13, weight: FontWeight.w800, color: fg),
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
                              style: AppTypography.body(13, weight: FontWeight.w800, color: fg),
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


/// Oyunun kendi rengi (kart kapağı, oyun çerçevesi): liste her gün değişse de oyun aynı renkte kalır. Renkler iki
/// temada da aynı kalan açık tonlar; üstündeki çizim `onTile`. Aynı kategoride iki oyun aynı rengi almaz.
Color gameTileOf(AppPalette p, GameKind kind) => switch (kind) {
  // Kelime: sarı, açık yeşil, limon.
  GameKind.dailyWord => p.tile6,
  GameKind.groups => p.tile5,
  GameKind.wordSearch => p.grn,
  // Zekâ: lila, gök mavisi, limon, nane-gök arası.
  GameKind.target => p.buanGlow,
  GameKind.sudoku => p.tile3,
  GameKind.merge2048 => Color.lerp(p.tile6, p.cta, .45)!,
  GameKind.chess => Color.lerp(p.tile2, p.tile3, .5)!,
  // Hız: kehribar, neon turkuaz.
  GameKind.speedTap => p.cta,
  GameKind.mathSprint => p.glow,
  // Bursa: nane, açık turkuaz, kiremit, pembe.
  GameKind.whereIsIt => p.tile2,
  GameKind.puzzle => p.tile4,
  GameKind.older => Color.lerp(p.cta, p.tile1, .5)!,
  GameKind.memory => p.tile1,
  GameKind.quiz || GameKind.other => p.sf2,
};

/// Oyun kartı: ızgarada kapaklı dikey kart, Kolay Modda / büyük yazıda yatay kart ([wide]). Ad, kısa tanıtım,
/// "Günlük" / "Sınırsız", kişisel rekor, "Bugün oynandı", "Yeni"; puanlı oyunda BU'AN rozeti, puanı alınınca "Bugün
/// alındı". Kartın tamamı tek dokunulabilir öğe; ekran okuyucu adı, kategoriyi ve durumu okur.
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.game,
    required this.onTap,
    this.playedToday = false,
    this.canEarn,
    this.earnedToday = false,
    this.record,
    this.isNew = false,
    this.wide = false,
    this.coverHeight = 96,
  });

  final Game game;
  final VoidCallback onTap;

  /// Günlük oyun bugün bitirildi.
  final bool playedToday;

  /// Puan şu an kazanılabilir (verilmezse oyunun hakkından): BU'AN rozeti.
  final bool? canEarn;

  /// Bugünün puanı alındı.
  final bool earnedToday;

  /// Kişisel rekor (rekor oyunlarında).
  final GameRecord? record;

  /// "Yeni" rozeti ([GameCardInfo.isNewFor]).
  final bool isNew;

  /// Yatay kart (tek sütun).
  final bool wide;

  /// Izgara kartında kapağın yüksekliği.
  final double coverHeight;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final info = GameCardInfo.of(l, game, record: record, playedToday: playedToday, isNew: isNew, canEarn: canEarn, earnedToday: earnedToday);
    return GameSurface(
      radius: wide ? AppRadii.lg : AppRadii.card,
      padding: wide ? const EdgeInsets.all(14) : EdgeInsets.zero,
      clipBehavior: wide ? Clip.none : Clip.antiAlias,
      onTap: onTap,
      tapHaptic: false,
      semanticLabel: info.semanticLabel(l),
      child: wide
          ? GameWideCardBody(kind: game.kind, info: info, description: game.localDescription(l))
          : GameGridCardBody(kind: game.kind, info: info, coverHeight: coverHeight),
    );
  }
}
