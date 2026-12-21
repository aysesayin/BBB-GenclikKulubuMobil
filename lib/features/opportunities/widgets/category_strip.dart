import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/opportunities/opportunity.dart';
import '../../../l10n/l10n.dart';
import 'easy_pill.dart';
import 'opp_icons.dart';
import 'opp_style.dart';

/// Kategori karoları: başta "Tümü" (tasarımdaki gibi, kategori seçili değilken seçili), sonra kullanım sırası;
/// 72 px sütun, 58 px karo; seçili → sticker (2,5 px ink çerçeve + 3/3 sert gölge). Seçiliye tekrar dokunmak kaldırır.
/// Kolay Mod: yatay kaydırma yerine 56 px çiplerden oluşan dikey sarmal.
class CategoryStrip extends StatelessWidget {
  const CategoryStrip({super.key, required this.categories, required this.selected, required this.onSelect});

  final List<OpportunityCategory> categories;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    if (categories.isEmpty) return const SizedBox(height: 16);
    if (context.easyMode) {
      return Semantics(
        label: l.oppCategoriesLabel,
        container: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              EasyPill(label: l.commonAll, icon: AppIcons.grid, color: p.tile6, selected: selected == null, onTap: () => onSelect(null)),
              // Görünen yazı yalnız ad; "seçili" durumdan, "seçimi kaldır" ipucundan okunur (iki kez "seçili" denmez).
              for (final c in categories)
                EasyPill(
                  label: l.categoryLabel(c.id, c.label),
                  icon: OppIcons.byKey(c.icon),
                  color: p.tone(c.tone),
                  selected: c.id == selected,
                  semanticHint: c.id == selected ? l.a11yEventsCategoryClearHint : null,
                  onTap: () => onSelect(c.id),
                ),
            ],
          ),
        ),
      );
    }
    // Büyük yazıda şerit ad satırıyla birlikte uzar, ad kesilmez (WCAG 1.4.4).
    final labelHeight = MediaQuery.textScalerOf(context).scale(12) * 1.3;
    return Semantics(
      label: l.oppCategoriesLabel,
      container: true,
      child: SizedBox(
        height: math.max(108, 16 + 58 + 6 + labelHeight + 8),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          itemCount: categories.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            if (i == 0) {
              final all = selected == null;
              return _CategoryTile(
                label: l.commonAll,
                semanticLabel: l.commonAll,
                icon: AppIcons.grid,
                color: p.tile6,
                selected: all,
                onTap: () => onSelect(null),
              );
            }
            final c = categories[i - 1];
            final isSelected = c.id == selected;
            final name = l.categoryLabel(c.id, c.label);
            return _CategoryTile(
              label: name,
              semanticLabel: name,
              semanticHint: isSelected ? l.a11yEventsCategoryClearHint : null,
              icon: OppIcons.byKey(c.icon),
              color: p.tone(c.tone),
              selected: isSelected,
              onTap: () => onSelect(c.id),
            );
          },
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.label,
    required this.semanticLabel,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
    this.semanticHint,
  });

  final String label, semanticLabel, icon;
  final String? semanticHint;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      scale: PressScale.small,
      selected: selected,
      semanticLabel: semanticLabel,
      semanticHint: semanticHint,
      borderRadius: BorderRadius.circular(AppRadii.tile),
      child: ExcludeSemantics(
        child: SizedBox(
          width: 72,
          child: Column(
            children: [
              AnimatedContainer(
                duration: AppDurations.chip,
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(AppRadii.tile),
                  border: selected ? Border.all(color: p.onTile, width: 2.5) : null,
                  boxShadow: selected ? [BoxShadow(color: p.onTile, offset: const Offset(3, 3))] : null,
                ),
                alignment: Alignment.center,
                child: AppIcon(icon, size: 24, color: p.onTile, strokeWidth: 2.1),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(12, weight: selected ? FontWeight.w900 : FontWeight.w700, color: p.ink, height: 1.3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Filtre çipleri: Popüler · Yakınımda · Yeni · Bitmek üzere · Favoriler. Kolay Mod: 56 px, sarmal.
class FilterStrip extends StatelessWidget {
  const FilterStrip({super.key, required this.selected, required this.onToggle});

  final OpportunityFilter? selected;
  final ValueChanged<OpportunityFilter> onToggle;

  static const _icons = {
    OpportunityFilter.popular: AppIcons.flame,
    OpportunityFilter.nearby: AppIcons.pinSimple,
    OpportunityFilter.newest: AppIcons.sparkle,
    OpportunityFilter.ending: AppIcons.clock,
    OpportunityFilter.favorites: AppIcons.heart,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (context.easyMode) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final f in OpportunityFilter.values)
              EasyPill(label: l.filterLabel(f), icon: _icons[f], selected: selected == f, onTap: () => onToggle(f)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: PillRow(
        children: [
          for (final f in OpportunityFilter.values)
            FilterPill(label: l.filterLabel(f), icon: _icons[f], selected: selected == f, onTap: () => onToggle(f)),
        ],
      ),
    );
  }
}
