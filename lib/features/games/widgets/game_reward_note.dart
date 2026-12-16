import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/games/game.dart';
import '../../../l10n/l10n.dart';

/// Oyun sonundaki puan satırı (tüm oyunlar ortak): kazanılan BUAN, onay, dönemin (gün/hafta) puanı alındı ya da giriş
/// çağrısı.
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
        child: Text(l.buanAmount(Fmt.signed(result.awarded)), textAlign: TextAlign.center, style: AppTypography.number(28, color: p.buanFill)),
      );
    }
    final text = result.signInRequired
        ? l.gameRewardSignIn
        : result.pending
        ? l.gameRewardPending
        : result.alreadyClaimed
        ? l.gameRewardAlreadyClaimed
        : null;
    if (text == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Text(text, textAlign: TextAlign.center, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut, height: 1.35)),
    );
  }
}

/// Oyun içi "Kazanırsan +X BUAN" ipucunun tutarı: dönem hakkı bittiyse (başka cihazda oynandı, hak doldu) 0 → ipucu
/// gösterilmez, oyun pratik olarak oynanır. Sınırsız oyunda ([Game.playsPerDay] null) tutar olduğu gibi.
extension GameRewardX on Game {
  int get earnableReward => playsPerDay == null || playsLeft > 0 ? reward : 0;
}

/// Bilinen oyunun yerelleştirilmiş adı/açıklaması (canlı katalog Türkçe gelir; bilinmeyende sunucu metni).
extension GameTextX on Game {
  String localTitle(AppLocalizations l) => switch (id) {
    GameIds.dailyWord => l.gameNameDailyWord,
    GameIds.whereIsIt => l.gameNameWhereIsIt,
    GameIds.quiz => l.gameNameQuiz,
    GameIds.memory => l.gameNameMemory,
    _ => title,
  };

  String localDescription(AppLocalizations l) => switch (id) {
    GameIds.dailyWord => l.gameDescDailyWord,
    GameIds.whereIsIt => l.gameDescWhereIsIt,
    GameIds.quiz => l.gameDescQuiz,
    GameIds.memory => l.gameDescMemory,
    _ => description,
  };
}
