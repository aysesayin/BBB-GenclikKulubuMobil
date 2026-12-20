import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../l10n/l10n.dart';
import 'game_reward_note.dart';

/// "Şu an kapalı" ekranı, Oyunlar'a dönüş düğmesiyle: panelden kapatılan oyun (`GameClosedGate`) ve canlıda
/// oynatılacak içeriği olmayan oyun (ör. Bilgi Yarışması'nda sunucu yeterli soru vermedi) aynı ekranı gösterir.
class GameClosedScreen extends StatelessWidget {
  const GameClosedScreen({super.key, required this.gameId});

  final String gameId;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: Game(id: gameId, title: '').localTitle(l), titleSize: 24),
          Expanded(
            child: EmptyState(
              title: l.gameSettingsClosedTitle,
              message: l.gameSettingsClosedBody,
              ctaLabel: l.gameSettingsBackToGames,
              onCta: () => context.go(Routes.games),
            ),
          ),
        ],
      ),
    );
  }
}
