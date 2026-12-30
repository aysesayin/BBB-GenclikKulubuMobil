import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import 'game_grid.dart';

/// Oyunlar sayfasının iskeleti (yeni düzende): alt başlık, özet çipleri, günün puan kartı, süzgeç ve ızgara. Sayfa başlığı
/// gerçek ([header]): ekran okuyucu sayfa adını hemen okur.
class GameHubSkeleton extends StatelessWidget {
  const GameHubSkeleton({super.key, required this.header, required this.bottom});

  final Widget header;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final single = GameGrid.singleColumn(context);
    Widget row(List<Widget> boxes) => Row(
      children: [
        for (var i = 0; i < boxes.length; i++) ...[if (i > 0) const SizedBox(width: 8), boxes[i]],
      ],
    );
    return Column(
      children: [
        header,
        Expanded(
          child: Shimmer(
            child: ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(20, 8, 20, bottom),
              children: [
                const SkeletonBox(height: 14, width: 240),
                const SizedBox(height: 14),
                row(const [
                  SkeletonBox(height: 36, width: 92, radius: AppRadii.pill),
                  SkeletonBox(height: 36, width: 104, radius: AppRadii.pill),
                ]),
                const SizedBox(height: 18),
                const SkeletonBox(height: 140, radius: AppRadii.card),
                const SizedBox(height: 24),
                const SkeletonBox(height: 22, width: 150),
                const SizedBox(height: 12),
                row(const [
                  SkeletonBox(height: 40, width: 64, radius: AppRadii.pill),
                  SkeletonBox(height: 40, width: 84, radius: AppRadii.pill),
                  SkeletonBox(height: 40, width: 72, radius: AppRadii.pill),
                ]),
                const SizedBox(height: 14),
                if (single) ...[
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    const SkeletonBox(height: 96, radius: AppRadii.lg),
                  ],
                ] else
                  for (var i = 0; i < 2; i++) ...[
                    if (i > 0) const SizedBox(height: GameGrid.gap),
                    row(const [
                      Expanded(child: SkeletonBox(height: 210, radius: AppRadii.card)),
                      Expanded(child: SkeletonBox(height: 210, radius: AppRadii.card)),
                    ]),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
