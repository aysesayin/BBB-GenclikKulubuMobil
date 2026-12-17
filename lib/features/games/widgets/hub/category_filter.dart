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

/// Seçili kategoride ızgarada oyun yok: kısa açıklama (oyunlar turdaysa yukarıyı gösterir).
class GameCategoryEmpty extends StatelessWidget {
  const GameCategoryEmpty({super.key, required this.inTour});

  final bool inTour;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Süzgeç seçilince beliren sonuç: ekran okuyucu kendiliğinden okur.
    return Semantics(liveRegion: true, child: _box(p, l));
  }

  Widget _box(AppPalette p, AppLocalizations l) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.lg)),
      child: Row(
        children: [
          AppIcon(inTour ? AppIcons.map : AppIcons.info, size: 22, color: p.mut),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              inTour ? l.gameHubEmptyInTour : l.gameHubEmptyCategory,
              style: AppTypography.body(14, weight: FontWeight.w700, height: 1.35, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}
