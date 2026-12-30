import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../l10n/l10n.dart';
import '../frame/game_look.dart';
import '../game_goal_text.dart';
import '../game_icons.dart';
import '../game_reward_note.dart';
import 'game_category.dart';

/// "Nasıl puan alırım?" alt sayfası (puan kartındaki düğme açar): üç kısa kural, ardından puan veren oyunlar "Günlük" ve
/// "Sınırsız" başlıkları altında, her birinin puan koşulu ve tutarıyla. Koşullar ve tutarlar panelden gelir. "Anladım"
/// altta sabit durur, yalnız içerik kayar.
class GamePointsInfo extends StatelessWidget {
  const GamePointsInfo({super.key, required this.games, required this.thresholdOf, required this.earnedToday});

  /// Oyunlar sayfasındaki oyunlar; puansız olanlar yazılmaz.
  final Iterable<Game> games;
  final int? Function(String gameId) thresholdOf;
  final bool Function(Game game) earnedToday;

  static Future<void> show(
    BuildContext context, {
    required Iterable<Game> games,
    int? Function(String gameId)? thresholdOf,
    required bool Function(Game game) earnedToday,
  }) => AppSheet.show<void>(
    context,
    scrollable: false,
    builder: (_) => GamePointsInfo(games: games, thresholdOf: thresholdOf ?? GameSettings.none.thresholdOf, earnedToday: earnedToday),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final paid = games.where((g) => g.reward > 0);
    final daily = [...paid.where((g) => GameKindInfo.isDaily(g.kind))];
    final unlimited = [...paid.where((g) => GameKindInfo.isUnlimited(g.kind))];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(l.gameInfoTitle, style: AppTypography.display(24, color: p.ink, height: 1.15)),
                ),
                const SizedBox(height: 14),
                _Rule(icon: GameIcons.target, text: l.gameInfoEarn),
                _Rule(icon: AppIcons.clock, text: l.gameInfoOnce),
                _Rule(icon: AppIcons.refresh, text: l.gameInfoRepeat),
                if (daily.isNotEmpty) ..._group(context, l.gameHubDaily, l.gameInfoDaily, daily),
                if (unlimited.isNotEmpty) ..._group(context, l.gameHubUnlimited, l.gameInfoUnlimited, unlimited),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        AppButton(label: l.gameFrameGotIt, icon: AppIcons.check, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }

  List<Widget> _group(BuildContext context, String title, String body, List<Game> games) {
    final p = context.palette;
    return [
      const SizedBox(height: 14),
      Semantics(
        header: true,
        child: Text(title, style: AppTypography.body(17, weight: FontWeight.w900, color: p.ink, height: 1.3)),
      ),
      const SizedBox(height: 2),
      Text(body, style: AppTypography.body(14, color: p.mut, height: 1.4)),
      const SizedBox(height: 10),
      DecoratedBox(
        decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, g) in games.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, indent: 12, endIndent: 12, color: p.line),
              _GameRow(game: g, goal: gameGoalText(context.l10n, g.id, thresholdOf(g.id)), earned: earnedToday(g)),
            ],
          ],
        ),
      ),
    ];
  }
}

/// Kural satırı: ikon + cümle.
class _Rule extends StatelessWidget {
  const _Rule({required this.icon, required this.text});

  final String icon, text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: ExcludeSemantics(child: AppIcon(icon, size: 20, color: p.teal, strokeWidth: 2.2)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AppTypography.body(15, color: p.ink, height: 1.4))),
        ],
      ),
    );
  }
}

/// Oyun satırı: renkli ikon karosu, ad, puan koşulu; sağda tutar, bugün alındıysa onay. Ekran okuyucu tek cümle okur.
class _GameRow extends StatelessWidget {
  const _GameRow({required this.game, required this.goal, required this.earned});

  final Game game;
  final String? goal;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final title = game.localTitle(l);
    final amount = Fmt.signed(game.reward);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: [title, ?goal, l.buanAmount(amount), if (earned) l.gameEarnedToday].join(', '),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: GameLook.tileOf(p, game.id), borderRadius: BorderRadius.circular(12)),
              alignment: Alignment.center,
              child: AppIcon(GameLook.iconOf(game.id), size: 20, color: GameLook.onTileOf(p, game.id), strokeWidth: 2.2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.3)),
                  if (goal case final g?) Text(g, style: AppTypography.body(14, color: p.mut, height: 1.35)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (earned)
              AppIcon(AppIcons.check, size: 20, color: p.successText, strokeWidth: 2.8)
            else
              Text(amount, style: AppTypography.body(16, weight: FontWeight.w900, color: p.purT)),
          ],
        ),
      ),
    );
  }
}
