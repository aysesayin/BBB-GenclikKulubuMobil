import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/theme/theme_color_controller.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'theme_mode_selector.dart';

/// "Tema rengi": Otomatik (web sitesindeki renk) ya da hazır ana renklerden biri → [ThemeColorController.setChoice].
/// Örnekler o anki temadaki (açık / koyu) tonla çizilir.
class ThemeColorPicker extends StatelessWidget {
  const ThemeColorPicker({super.key});

  static String nameOf(AppLocalizations l, ThemeColorChoice c) => switch (c) {
        ThemeColorChoice.turquoise => l.themeColorTurquoise,
        ThemeColorChoice.blue => l.themeColorBlue,
        ThemeColorChoice.purple => l.themeColorPurple,
        ThemeColorChoice.pink => l.themeColorPink,
        ThemeColorChoice.orange => l.themeColorOrange,
        ThemeColorChoice.green => l.themeColorGreen,
      };

  @override
  Widget build(BuildContext context) {
    // Denetleyicisi verilmemiş ekran testlerinde çizilmez; uygulamada her zaman vardır (GenclikApp).
    final c = context.watch<ThemeColorController?>();
    if (c == null) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    final base = p.isDark ? AppPalette.dark : AppPalette.light;
    final choice = c.choice;
    return LabeledSegment(
      label: l.themeColorTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _AutoChip(color: c.site.applyTo(base).primary, selected: choice == null, onTap: () => c.setChoice(null)),
              for (final option in ThemeColorChoice.values)
                _Swatch(
                  color: BrandColors(primary: option.color).applyTo(base).primary,
                  label: nameOf(l, option),
                  selected: choice == option,
                  onTap: () => c.setChoice(option),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            choice == null ? l.themeColorAutoNote : l.themeColorOwnNote(nameOf(l, choice)),
            style: AppTypography.body(12, color: p.mut),
          ),
        ],
      ),
    );
  }
}

/// Yuvarlak renk örneği; seçiliyse mürekkep halka ve onay işareti.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.label, required this.selected, required this.onTap});

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = context.touchTarget;
    return Pressable(
      onTap: onTap,
      circle: true,
      selected: selected,
      semanticLabel: label,
      scale: PressScale.small,
      haptic: PressHaptic.selection,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: selected ? p.ink : Colors.transparent, width: 2.5),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: p.line)),
          child: selected ? Center(child: AppIcon(AppIcons.check, size: size * .42, color: p.onTile, strokeWidth: 3)) : null,
        ),
      ),
    );
  }
}

/// "Otomatik" hapı: sitedeki rengin noktası + etiket.
class _AutoChip extends StatelessWidget {
  const _AutoChip({required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final size = context.touchTarget;
    final radius = BorderRadius.circular(size / 2);
    return Pressable(
      onTap: onTap,
      borderRadius: radius,
      selected: selected,
      semanticLabel: l.themeColorAuto,
      scale: PressScale.small,
      haptic: PressHaptic.selection,
      child: Container(
        height: size,
        padding: const EdgeInsetsDirectional.only(start: 6, end: 14),
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: radius,
          border: Border.all(color: selected ? p.ink : p.line, width: selected ? 2.5 : 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size - 16,
              height: size - 16,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: p.line)),
              child: selected ? Center(child: AppIcon(AppIcons.check, size: size * .34, color: p.onTile, strokeWidth: 3)) : null,
            ),
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: Text(l.themeColorAuto, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
            ),
          ],
        ),
      ),
    );
  }
}
