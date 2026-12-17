import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/daily_tour_store.dart';
import '../../../l10n/l10n.dart';
import '../games_routes.dart';
import 'daily_tour_card.dart';
import 'frame/game_look.dart';

/// Oyun sonu ekranındaki Günün Turu düğmesi (her oyunun sonuç panelinde).
///
/// - Oyun bugünün turunda değilse ya da henüz bitmediyse hiçbir şey çizmez. Yüksekliği 0 kalmalı: sonuç paneli
///   (`GameResultPanel.next`) boşluğunu buna bakarak kaldırır.
/// - Turda bitmemiş adım varsa "Sıradaki: Bursa Yapbozu" (solda sıradaki oyunun ikonu, sağda ok): bu oyunun ekranını
///   sıradaki oyunun ekranıyla değiştirir.
/// - Tur bittiyse "Tur tamam · Özeti gör" (kupa ikonlu): Oyunlar sayfasına gider (özet kartı ve Paylaş orada).
///
/// Sonuç ekranının ana eylemidir: büyük sarı düğme; altındaki "Sonucu paylaş" çerçeveli (ikincil).
///
/// Turu dinler: oyun bitip `GamesRepository.finish` çalışınca kendiliğinden görünür. Tur DI'da kayıtlı değilse
/// (oyun testleri) hiçbir şey çizmez.
class TourNextButton extends StatelessWidget {
  const TourNextButton({super.key, required this.gameId});

  final String gameId;

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<DailyTourController>()) return const SizedBox.shrink();
    final tour = sl<DailyTourController>();
    return ListenableBuilder(
      listenable: tour,
      builder: (context, _) {
        final l = context.l10n;
        final today = tour.today;
        final step = today?.stepOf(gameId);
        if (today == null || step == null || !step.finished) return const SizedBox.shrink();
        if (today.complete) {
          return AppButton(
            label: l.gameTourSeeSummary,
            icon: AppIcons.trophy,
            trailingIcon: AppIcons.chevronRight,
            onPressed: () => context.go(Routes.games),
          );
        }
        final next = tour.nextAfter(gameId);
        final route = next == null ? null : GameRoutes.of(next);
        if (next == null || route == null) return const SizedBox.shrink();
        return AppButton(
          label: l.gameTourNext(DailyTourCard.nameOf(l, next)),
          icon: GameLook.iconOf(next),
          trailingIcon: AppIcons.chevronRight,
          onPressed: () => context.pushReplacement(route, extra: tour.gameOf(next)),
        );
      },
    );
  }
}
