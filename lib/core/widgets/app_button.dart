import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_icon.dart';
import 'pressable.dart';
import 'unbroken_text.dart';

enum AppButtonVariant {
  /// Sarı CTA, ink metin, altta 4 px "kabartma" gölge — "Fırsatı Yakala".
  cta,

  /// Mor BUAN dolgu, beyaz metin — "BUAN ile Al".
  buan,

  /// Turkuaz 2 px çerçeve — "Takvime ekle".
  outline,

  /// Ink 2 px çerçeve (nötr ikincil) — "Kartımı göster".
  outlineInk,

  /// Açık gri (`line`) 2 px çerçeve, ink metin — "Vazgeç", "Giriş yap".
  outlineLine,

  /// Yalnız metin — "Misafir olarak gez".
  text,
}

enum AppButtonSize { large, medium, small }

/// Tasarım sistemi butonu: 56 / 48 / 40 px (büyük yazıda uzar), tam yuvarlak.
/// [onPressed] null → pasif ("Kontenjan dolu").
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.cta,
    this.size = AppButtonSize.large,
    this.icon,
    this.trailingIcon,
    this.busy = false,
    this.expand = true,
    this.semanticLabel,
    this.fontSize,
  });

  const AppButton.buan({super.key, required this.label, required this.onPressed, this.size = AppButtonSize.large, this.icon, this.trailingIcon, this.busy = false, this.expand = true, this.semanticLabel, this.fontSize})
      : variant = AppButtonVariant.buan;

  const AppButton.outline({super.key, required this.label, required this.onPressed, this.size = AppButtonSize.medium, this.icon, this.trailingIcon, this.busy = false, this.expand = true, this.semanticLabel, this.fontSize})
      : variant = AppButtonVariant.outline;

  const AppButton.text({super.key, required this.label, required this.onPressed, this.size = AppButtonSize.medium, this.icon, this.trailingIcon, this.busy = false, this.expand = true, this.semanticLabel, this.fontSize})
      : variant = AppButtonVariant.text;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final String? icon;

  /// Metnin sağında ikon (ör. "Detaya git →").
  final String? trailingIcon;
  final bool busy;
  final bool expand;
  final String? semanticLabel;

  /// Metin boyutu (varsayılan 56 px → 17, diğerleri → 15). Yan yana iki buton için 15–16.
  final double? fontSize;

  double get _height => switch (size) {
        AppButtonSize.large => 56,
        AppButtonSize.medium => 48,
        AppButtonSize.small => 40,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPressed != null && !busy;
    final disabled = onPressed == null;
    final (Color bg, Color fg, Color? shadow, Color? border) = switch (variant) {
      _ when disabled => (p.sf2, p.mut, null, null),
      AppButtonVariant.cta => (p.cta, p.onCta, p.ctaShadow, null),
      AppButtonVariant.buan => (p.buanFill, p.onBuan, p.buanShadow, null),
      AppButtonVariant.outline => (Colors.transparent, p.teal, null, p.teal),
      AppButtonVariant.outlineInk => (Colors.transparent, p.ink, null, p.ink),
      AppButtonVariant.outlineLine => (Colors.transparent, p.ink, null, p.line),
      AppButtonVariant.text => (Colors.transparent, p.teal, null, null),
    };
    final base = size == AppButtonSize.large ? AppTypography.buttonL : AppTypography.buttonM;
    final style = fontSize == null ? base : base.copyWith(fontSize: fontSize);

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 3, color: fg)),
          )
        else if (icon != null)
          Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: AppIcon(icon!, size: 20, color: fg, strokeWidth: 2.4)),
        // Dar yerde ya da büyük yazıda metin kesilmez, iki satıra iner (WCAG 1.4.4); düğme yüksekliği uzar. Sığmayan
        // tek sözcük ortasından bölünmez, biraz küçülür.
        Flexible(
          child: UnbrokenText(label, style: style.copyWith(color: fg), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
        ),
        if (trailingIcon != null && !busy)
          Padding(padding: const EdgeInsetsDirectional.only(start: 8), child: AppIcon(trailingIcon!, size: 20, color: fg, strokeWidth: 2.4)),
      ],
    );

    // Kabartmalı (cta / buan) buton basılınca gölgesine iner; çerçeveli / metin buton temadaki gibi küçülür ve örtü alır.
    return Pressable(
      onTap: enabled ? onPressed : null,
      haptic: PressHaptic.light,
      scale: shadow == null ? PressScale.regular : PressScale.none,
      overlay: shadow == null,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      semanticLabel: semanticLabel,
      builder: (context, states) {
        final lift = shadow == null ? 0.0 : (states.contains(WidgetState.pressed) ? 2.0 : 4.0);
        return AnimatedContainer(
          duration: context.interaction.pressIn,
          constraints: BoxConstraints(minHeight: _height),
          margin: EdgeInsets.only(top: shadow == null ? 0 : 4 - lift, bottom: lift),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(_height / 2),
            border: border == null ? null : Border.all(color: border, width: 2),
            boxShadow: shadow == null ? null : [BoxShadow(color: shadow, offset: Offset(0, lift))],
          ),
          child: content,
        );
      },
    );
  }
}

/// 48×48 yuvarlak ikon butonu (AppSpacing.minTouch) (geri, ara, zil…). Erişilebilirlik etiketi zorunlu.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.background,
    this.color,
    this.shadow = false,
    this.badge = false,
    this.size = AppSpacing.minTouch,
    this.iconSize = 22,
    this.toggled,
  });

  final String icon;
  final String semanticLabel;

  /// Aç / kapa düğmesi (ör. fener): ekran okuyucu "açık / kapalı" der.
  final bool? toggled;
  final VoidCallback? onPressed;
  final Color? background, color;
  final bool shadow;

  /// Sağ üstte okunmamış noktası.
  final bool badge;
  final double size, iconSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onPressed,
      scale: PressScale.small,
      circle: true,
      semanticLabel: semanticLabel,
      toggled: toggled,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: background,
          shape: BoxShape.circle,
          boxShadow: shadow ? p.cardShadow : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            AppIcon(icon, size: iconSize, color: color ?? p.ink, strokeWidth: 2.3),
            if (badge)
              PositionedDirectional(
                top: 11,
                end: 12,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: p.hotFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: background ?? p.sf, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
