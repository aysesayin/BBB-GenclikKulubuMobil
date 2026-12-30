import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/game_day_store.dart';
import '../../../l10n/l10n.dart';
import '../games_routes.dart';
import 'frame/game_look.dart';
import 'game_reward_note.dart';

/// Günlük bulmacanın sonuç ekranında ana düğme: bugün puanı alınmamış sıradaki oyun ("Sıradaki: Bursa Yapbozu"). Bu
/// oyunun ekranını onunla değiştirir. Puan verecek oyun kalmadıysa "Oyunlara dön".
///
/// Günlük kaydı dinler: biten oyunun puanı işlenince kendiliğinden güncellenir. Kayıt ya da katalog yoksa (oyun
/// bağlantıyla açıldı, DI'sız test) hiçbir şey çizmez: yüksekliği 0 kalır, sonuç paneli boşluğunu da kaldırır.
class GameNextButton extends StatelessWidget {
  const GameNextButton({super.key, required this.gameId});

  final String gameId;

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<GameDayController>()) return const SizedBox.shrink();
    final day = sl<GameDayController>();
    return ListenableBuilder(
      listenable: day,
      builder: (context, _) {
        if (!day.hasRewards) return const SizedBox.shrink();
        final l = context.l10n;
        final next = day.nextEarnable(gameId);
        final route = next == null ? null : GameRoutes.of(next.id);
        if (next == null || route == null) {
          return AppButton(
            label: l.gameSettingsBackToGames,
            trailingIcon: AppIcons.chevronRight,
            onPressed: () => context.go(Routes.games),
          );
        }
        return AppButton(
          label: l.gameNextUp(next.localTitle(l)),
          icon: GameLook.iconOf(next.id),
          trailingIcon: AppIcons.chevronRight,
          onPressed: () => context.pushReplacement(route, extra: next),
        );
      },
    );
  }
}
