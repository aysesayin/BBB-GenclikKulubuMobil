import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../game_icons.dart';
import 'game_category.dart';

/// Kategori süzgeci: Tümü · Kelime · Zekâ · Hız · Bursa (yalnız katalogda oyunu olan kategoriler). Normalde yatay
/// kayan şerit; Kolay Modda / büyük yazıda alt alta kırılan çipler ([wrap]).
class GameCategoryFilter extends StatelessWidget {
  const GameCategoryFilter({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelect,
    this.wrap = false,
  });

  final List<GameCategory> categories;

  /// null = Tümü.
  final GameCategory? selected;
  final ValueChanged<GameCategory?> onSelect;
  final bool wrap;

  static String iconOf(GameCategory c) => switch (c) {
    GameCategory.word => GameIcons.word,
    GameCategory.brain => GameIcons.target,
    GameCategory.speed => GameIcons.speedTap,
    GameCategory.bursa => AppIcons.pin,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final pills = [
      FilterPill(label: l.gameHubCatAll, selected: selected == null, onTap: () => onSelect(null)),
      for (final c in categories)
        FilterPill(label: c.label(l), icon: iconOf(c), selected: selected == c, onTap: () => onSelect(c)),
    ];
    if (!wrap) return PillRow(children: pills);
    return Padding(
      padding: AppSpacing.screenPadding,
      child: Wrap(spacing: 8, runSpacing: 8, children: pills),
    );
  }
}
