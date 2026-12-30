import 'package:flutter/material.dart';

import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/repositories/game_day_store.dart';
import '../../../l10n/l10n.dart';

/// Oyun sonundaki puan satırı (tüm oyunlar ortak): kazanılan BUAN (mor hap içinde coin + tutar), ya da bilgi kutusu:
/// dönemin (gün/hafta) puanı alındı, puan işleniyor, giriş çağrısı, bulmaca daha önce çözülmüştü (tekrar).
/// Puansız oyunda (görev tanımlı değil) hiçbir şey çizmez.
class GameRewardNote extends StatelessWidget {
  const GameRewardNote({super.key, required this.result});

  final GameScoreResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    if (result.awarded > 0) {
      return Semantics(
        liveRegion: true,
        child: Center(
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 20, 8),
            decoration: BoxDecoration(
              color: p.purS,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: p.buanGlow),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ExcludeSemantics(child: BuanCoin(size: 32, ring: true)),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    l.buanAmount(Fmt.signed(result.awarded)),
                    textAlign: TextAlign.center,
                    style: AppTypography.number(24, color: p.purT, height: 1.15),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final (text, icon) = result.signInRequired
        ? (l.gameRewardSignIn, AppIcons.user)
        : result.pending
        ? (l.gameRewardPending, AppIcons.clock)
        : result.alreadyClaimed
        ? (l.gameRewardAlreadyClaimed, AppIcons.check)
        : result.repeat
        ? (l.gameRewardRepeat, AppIcons.info)
        : (null, null);
    if (text == null || icon == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Row(
          children: [
            ExcludeSemantics(child: AppIcon(icon, size: 20, color: p.mut, strokeWidth: 2.3)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut, height: 1.35)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Oyun içi "Kazanırsan +X BUAN" ipucunun tutarı: dönem hakkı bittiyse (başka cihazda oynandı, hak doldu) 0 → ipucu
/// gösterilmez, oyun pratik olarak oynanır. Sınırsız oyunda ([Game.playsPerDay] null) tutar olduğu gibi.
extension GameRewardX on Game {
  int get earnableReward => playsPerDay == null || playsLeft > 0 ? reward : 0;
}

/// [game]'den şu an kazanılabilecek BU'AN: puansızsa, hakkı bittiyse ya da puanı bu cihazda bugün alındıysa 0 (katalog
/// ekran açılırken geldiği için aynı ekranda ikinci oyunda da doğru).
int earnableNow(Game? game) {
  if (game == null) return 0;
  final day = sl.isRegistered<GameDayController>() ? sl<GameDayController>() : null;
  return day == null || day.canEarn(game) ? game.earnableReward : 0;
}

/// Bilinen oyunun yerelleştirilmiş adı/açıklaması (canlı katalog Türkçe gelir; bilinmeyende sunucu metni).
extension GameTextX on Game {
  String localTitle(AppLocalizations l) => switch (id) {
    GameIds.dailyWord => l.gameNameDailyWord,
    GameIds.whereIsIt => l.gameNameWhereIsIt,
    GameIds.quiz => l.gameNameQuiz,
    GameIds.memory => l.gameNameMemory,
    GameIds.puzzle => l.gameNamePuzzle,
    GameIds.groups => l.gameNameGroups,
    GameIds.older => l.gameNameOlder,
    GameIds.wordSearch => l.gameNameWordSearch,
    GameIds.target => l.gameNameTarget,
    GameIds.sudoku => l.gameNameSudoku,
    GameIds.speedTap => l.gameNameSpeedTap,
    GameIds.mathSprint => l.gameNameMathSprint,
    GameIds.merge2048 => l.gameNameMerge,
    GameIds.chess => l.gameNameChess,
    _ => title,
  };

  String localDescription(AppLocalizations l) => switch (id) {
    GameIds.dailyWord => l.gameDescDailyWord,
    GameIds.whereIsIt => l.gameDescWhereIsIt,
    GameIds.quiz => l.gameDescQuiz,
    GameIds.memory => l.gameDescMemory,
    GameIds.puzzle => l.gameDescPuzzle,
    GameIds.groups => l.gameDescGroups,
    GameIds.older => l.gameDescOlder,
    GameIds.wordSearch => l.gameDescWordSearch,
    GameIds.target => l.gameDescTarget,
    GameIds.sudoku => l.gameDescSudoku,
    GameIds.speedTap => l.gameDescSpeedTap,
    GameIds.mathSprint => l.gameDescMathSprint,
    GameIds.merge2048 => l.gameDescMerge,
    GameIds.chess => l.gameDescChess,
    _ => description,
  };
}
