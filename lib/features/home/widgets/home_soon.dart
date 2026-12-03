import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/home_view_model.dart';

/// Canlıda backend'i henüz olmayan Keşfet bölümü (hikâye, görev, fırsat, lig): tasarımdaki yerinde ve başlığıyla,
/// içinde sahte veri yerine "Yakında" kartı. Veri gelince aynı yerde gerçek blok çizilir.
class HomeSoonSection extends StatelessWidget {
  const HomeSoonSection({super.key, required this.block, this.large = false});

  final HomeBlock block;

  /// Kolay Mod: büyük metin.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (title, message, icon, color) = switch (block) {
      HomeBlock.stories => (l.homeSoonStoriesTitle, l.homeSoonStoriesMessage, AppIcons.megaphone, p.tile2),
      HomeBlock.tasks => (l.homeTasksTitle, l.homeSoonTasksMessage, AppIcons.steps, p.tile3),
      HomeBlock.deals => (l.homeDealsTitle, l.homeSoonDealsMessage, AppIcons.tag, p.tile1),
      HomeBlock.league => (l.homeSoonLeagueTitle, l.homeSoonLeagueMessage, AppIcons.trophy, p.yelS),
      _ => (l.commonComingSoon, l.comingSoonMessage, AppIcons.sparkle, p.tile4),
    };
    return Padding(
      padding: EdgeInsets.only(top: block == HomeBlock.stories ? 18 : 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: title),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: AppCard(
              semanticLabel: l.homeSoonItemSemantics(title),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  IconTile(icon: icon, color: color, size: 48, radius: 14, iconSize: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HomeSoonBadge(),
                        const SizedBox(height: 6),
                        Text(message, style: AppTypography.body(large ? 16 : 13, color: p.mut, height: 1.35)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mor "Yakında" rozeti (kart, kısayol, Kolay Mod kartı).
class HomeSoonBadge extends StatelessWidget {
  const HomeSoonBadge({super.key, this.compact = false});

  /// Kısayol ızgarasında küçük boy.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TagBadge(
      label: context.l10n.commonComingSoon,
      background: p.purS,
      foreground: p.purT,
      fontSize: compact ? 10 : 12,
      radius: compact ? 8 : 10,
    );
  }
}

/// Başlıkta BUAN bakiye çipinin yerinde: jeton + "Yakında" (puan backend'i gelene dek). Dokununca BUAN sekmesi.
class HomeSoonWalletChip extends StatelessWidget {
  const HomeSoonWalletChip({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      button: true,
      label: l.homeSoonWalletSemantics,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => context.go(Routes.buan),
        child: Container(
          height: 36,
          padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
          decoration: BoxDecoration(color: p.purS, borderRadius: BorderRadius.circular(18)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BuanCoin(),
              const SizedBox(width: 6),
              Text(l.commonComingSoon, style: AppTypography.body(13, weight: FontWeight.w800, color: p.purT)),
            ],
          ),
        ),
      ),
    );
  }
}
