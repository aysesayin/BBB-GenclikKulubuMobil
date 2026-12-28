import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_icon_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'theme_mode_selector.dart';

/// "Uygulama ikonu": Otomatik (panelde seçilen) ya da dönem ikonlarından biri → [AppIconController.setChoice].
/// İkon değiştiremeyen ortamda (web, masaüstü) çizilmez.
class AppIconPicker extends StatelessWidget {
  const AppIconPicker({super.key});

  static String nameOf(AppLocalizations l, AppIconChoice c) => switch (c) {
        AppIconChoice.standard => l.appIconStandard,
        AppIconChoice.winter => l.appIconWinter,
        AppIconChoice.national => l.appIconNational,
        AppIconChoice.religious => l.appIconReligious,
        AppIconChoice.celebration => l.appIconCelebration,
      };

  @override
  Widget build(BuildContext context) {
    // Denetleyicisi verilmemiş ekran testlerinde çizilmez; uygulamada her zaman vardır (GenclikApp).
    final c = context.watch<AppIconController?>();
    if (c == null || !c.supported) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    final choice = c.choice;
    final note = choice == null ? l.appIconAutoNote(nameOf(l, c.site)) : l.appIconOwnNote(nameOf(l, choice));
    final android = Theme.of(context).platform == TargetPlatform.android;
    return LabeledSegment(
      label: l.appIconTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _AutoChip(icon: c.site, selected: choice == null, onTap: () => c.setChoice(null)),
              for (final option in AppIconChoice.values)
                _IconTile(
                  icon: option,
                  label: nameOf(l, option),
                  selected: choice == option,
                  onTap: () => c.setChoice(option),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(android ? '$note ${l.appIconAndroidNote}' : note, style: AppTypography.body(12, color: p.mut)),
        ],
      ),
    );
  }
}

/// Simgenin küçük görseli (telefondaki gibi köşeleri yuvarlak).
class _Thumb extends StatelessWidget {
  const _Thumb({required this.icon, required this.size});

  final AppIconChoice icon;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * .2237),
        child: Image.asset(icon.asset, width: size, height: size, excludeFromSemantics: true),
      );
}

/// İkon seçeneği; seçiliyse mürekkep çerçeve ve köşede onay işareti.
class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, required this.label, required this.selected, required this.onTap});

  final AppIconChoice icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Dokunma alanından biraz büyük: ikonun ayrıntısı seçilebilsin.
    final size = context.touchTarget + 8;
    final radius = BorderRadius.circular(size * .3);
    return Pressable(
      onTap: onTap,
      borderRadius: radius,
      selected: selected,
      semanticLabel: label,
      scale: PressScale.small,
      haptic: PressHaptic.selection,
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: selected ? p.ink : Colors.transparent, width: 2.5),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _Thumb(icon: icon, size: size - 11),
            if (selected)
              PositionedDirectional(
                end: -6,
                bottom: -6,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle, border: Border.all(color: p.sf, width: 2)),
                  child: Center(child: AppIcon(AppIcons.check, size: 11, color: p.sf, strokeWidth: 3)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Otomatik" hapı: panelde seçili ikonun küçük görseli + etiket.
class _AutoChip extends StatelessWidget {
  const _AutoChip({required this.icon, required this.selected, required this.onTap});

  final AppIconChoice icon;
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
      semanticLabel: l.appIconAuto,
      scale: PressScale.small,
      haptic: PressHaptic.selection,
      child: Container(
        height: size,
        padding: const EdgeInsetsDirectional.only(start: 8, end: 14),
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: radius,
          border: Border.all(color: selected ? p.ink : p.line, width: selected ? 2.5 : 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Thumb(icon: icon, size: size - 18),
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: Text(l.appIconAuto, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
            ),
          ],
        ),
      ),
    );
  }
}
