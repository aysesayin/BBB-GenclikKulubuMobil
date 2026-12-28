import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_icon.dart';
import 'pressable.dart';

/// Filtre çipi (40 px): seçili → ink dolgu, değil → yüzey + 1.5 px çizgi.
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.height = 40,
    this.horizontalPadding = 14,
    this.fontSize = 14,
    this.locale,
  });

  final String label;

  /// Etiket arayüz dilinden başka bir dildeyse o dil (ekran okuyucu ve yazı tipi seçimi için).
  final Locale? locale;
  final bool selected;
  final VoidCallback onTap;
  final String? icon;

  /// Tasarımdaki küçük çipler için (ör. yaş grubu 36 px / 12 px / 13 px); varsayılan filtre çipi 40 / 14 / 14.
  final double height, horizontalPadding, fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = selected ? p.bg : p.ink;
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.light,
      scale: PressScale.small,
      selected: selected,
      borderRadius: BorderRadius.circular(height / 2),
      // Seçili çip ink dolgulu: örtü zemin renginde ki basış görünsün.
      overlayColor: selected ? p.bg : null,
      // Büyük yazıda (WCAG 1.4.4) çip [height]'ın altına inmez, içeriğe göre uzar.
      child: AnimatedContainer(
        duration: AppDurations.chip,
        constraints: BoxConstraints(minHeight: height),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 2),
        decoration: BoxDecoration(
          color: selected ? p.ink : p.sf,
          borderRadius: BorderRadius.circular(height / 2),
          border: selected ? null : Border.all(color: p.line, width: 1.5),
        ),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[AppIcon(icon!, size: 16, color: fg, strokeWidth: 2.4), const SizedBox(width: 6)],
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text(
                    label,
                    locale: locale,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(fontSize, weight: FontWeight.w900, color: fg),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Yatay kaydırılan çip şeridi (20 px kenar boşluklu).
class PillRow extends StatelessWidget {
  const PillRow({super.key, required this.children, this.padding = const EdgeInsets.symmetric(horizontal: 20), this.gap = 8});

  final List<Widget> children;
  final EdgeInsets padding;
  final double gap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(width: gap), children[i]]]),
      );
}

/// Segment sekmeleri (Kazan / Pazar / Lig): yüzey2 zemin, seçili beyaz kart.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({super.key, required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 2, end: i == labels.length - 1 ? 0 : 2),
                child: Pressable(
                  onTap: () => onChanged(i),
                  haptic: PressHaptic.selection,
                  selected: i == index,
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedContainer(
                    duration: AppDurations.fast,
                    constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == index ? p.sf : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      // Seçili sekme zeminden ≥ 3:1 çerçeveyle ayrılır (WCAG 1.4.11): beyaz kart gri zeminde tek başına seçilmez.
                      border: i == index ? Border.all(color: p.borderStrong, width: 1.5) : null,
                      boxShadow: i == index ? [BoxShadow(color: p.shadowColor, blurRadius: 6, offset: const Offset(0, 2))] : null,
                    ),
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(14, weight: i == index ? FontWeight.w900 : FontWeight.w800, color: i == index ? p.ink : p.mut),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Küçük etiket rozeti (ör. "%25", "BÜYÜK ÖDÜL", "Popüler").
class TagBadge extends StatelessWidget {
  const TagBadge({super.key, required this.label, this.background, this.foreground, this.fontSize = 13, this.radius = 10, this.maxLines = 1});

  final String label;
  final Color? background, foreground;
  final double fontSize, radius;

  /// Uzun yönlendirme metni için 2 verilebilir (satırlar ortalanır). Sığmayan metin "…" ile biter, kesik kalmaz.
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: fontSize < 12 ? 8 : 10, vertical: 4),
      decoration: BoxDecoration(color: background ?? p.chip, borderRadius: BorderRadius.circular(radius)),
      child: Text(
        label,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: maxLines > 1 ? TextAlign.center : null,
        style: AppTypography.body(fontSize, weight: FontWeight.w900, color: foreground ?? p.onChip),
      ),
    );
  }
}
