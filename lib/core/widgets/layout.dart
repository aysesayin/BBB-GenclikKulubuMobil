import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_theme.dart';
import 'app_button.dart';
import 'app_icon.dart';
import 'app_icons.dart';
import 'pressable.dart';
import 'unbroken_text.dart';

/// İçeriği bulunduğu genişlikte dizer; yüksekliğe sığmazsa (dar ekran, büyük yazı) orantılı küçültür.
/// Normal boyutta içerik olduğu gibi çizilir. Sabit boyutlu görsel kutularda (kart yüzü, baloncuk) taşma yerine.
class ShrinkToFit extends StatelessWidget {
  const ShrinkToFit({super.key, required this.child, this.alignment = Alignment.center, this.fillHeight = false});

  final Widget child;
  final AlignmentGeometry alignment;

  /// Sığdığında içerik kutunun tüm yüksekliğini alır (ör. `spaceBetween` hizalı sütunlar için). Sütun
  /// `MainAxisSize.min` olmalı; yükseklik sınırsız verildiğinden `Spacer` / `Expanded` kullanılamaz.
  final bool fillHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: SizedBox(
            width: c.maxWidth,
            child: fillHeight && c.hasBoundedHeight
                ? ConstrainedBox(constraints: BoxConstraints(minHeight: c.maxHeight), child: child)
                : child,
          ),
        ),
      );
}

/// Yüzey kartı: r22, `sh` gölgesi. [onTap] verilirse dokunulabilir.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(16), this.radius = AppRadii.lg, this.color, this.semanticLabel, this.clip = false});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final String? semanticLabel;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final br = BorderRadius.circular(radius);
    final body = Padding(padding: padding, child: child);
    final card = DecoratedBox(
      decoration: BoxDecoration(color: color ?? p.sf, borderRadius: br, boxShadow: p.cardShadow),
      child: clip ? ClipRRect(borderRadius: br, child: body) : body,
    );
    if (onTap == null) return Semantics(label: semanticLabel, container: true, child: card);
    // Dokunulabilir kart temadaki gibi basılınca küçülür, örtü alır, klavyeyle odak halkası gösterir.
    return Pressable(onTap: onTap, borderRadius: br, semanticLabel: semanticLabel, child: card);
  }
}

/// Pastel kare ikon karosu (kısayol / kategori): 58×58, r20, ink ikon.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, required this.color, this.size = 58, this.radius = AppRadii.tile, this.iconSize = 26, this.border, this.shadow});

  final String icon;
  final Color color;
  final double size, radius, iconSize;
  final BoxBorder? border;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), border: border, boxShadow: shadow),
        alignment: Alignment.center,
        child: AppIcon(icon, size: iconSize, color: context.palette.onTile, strokeWidth: 2),
      );
}

/// Bölüm başlığı + "Tümü" bağlantısı.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction, this.padding = AppSpacing.screenPadding});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heading = Semantics(header: true, child: UnbrokenText(title, style: AppTypography.sectionTitle.copyWith(color: p.ink)));
    final action = onAction == null
        ? null
        : TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch), padding: const EdgeInsets.symmetric(horizontal: 4), foregroundColor: p.teal),
            child: Text(actionLabel ?? context.l10n.commonSeeAll, style: AppTypography.body(14, weight: FontWeight.w800, color: p.teal)),
          );
    // Büyük yazıda (≥ 1.5) başlık tam genişliği alır, sığmazsa eylem alt satıra iner: sözcük ortadan bölünmez (WCAG 1.4.4).
    if (action != null && MediaQuery.textScalerOf(context).scale(10) >= 15) {
      return Padding(
        padding: padding,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [heading, action],
        ),
      );
    }
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [Expanded(child: heading), ?action],
      ),
    );
  }
}

/// Sayfa başlığı ekranın adıdır (WCAG 2.4.2): AppBar gibi Android'de ekran açılınca okunur; iOS'ta VoiceOver
/// zaten ilk öğeye (başlığa) gider.
bool? namesRouteOf(BuildContext context) => switch (Theme.of(context).platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => null,
      _ => true,
    };

/// Alt ekran başlığı: 44 px geri + Baloo başlık + sağ aksiyonlar.
/// Tasarımdaki `padding: 52px 20px 0 8px` → güvenli alan + 8 px.
class AppBackHeader extends StatelessWidget {
  const AppBackHeader({super.key, required this.title, this.trailing = const [], this.onBack, this.titleSize = 26, this.color});

  final String title;
  final List<Widget> trailing;
  final VoidCallback? onBack;
  final double titleSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = color ?? p.ink;
    // Çok büyük yazıda (telefon %150 üstü, WCAG 1.4.4) başlık iki satıra iner, sağdaki eylemler alt satıra geçer:
    // tek satırda "Tümünü okundu yap" gibi metin düğmeleri başlığı ezip taşar.
    final stacked = trailing.isNotEmpty && MediaQuery.textScalerOf(context).scale(10) > 15;
    final head = Row(
      children: [
        AppIconButton(
          icon: AppIcons.back,
          semanticLabel: context.l10n.commonBack,
          color: fg,
          iconSize: 24,
          onPressed: onBack ?? () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            header: true,
            namesRoute: namesRouteOf(context),
            child: UnbrokenText(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.display(titleSize, color: fg)),
          ),
        ),
        if (!stacked) for (final t in trailing) ...[const SizedBox(width: 8), t],
      ],
    );
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(8, MediaQuery.paddingOf(context).top + 8, 20, 0),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                head,
                Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 4, children: trailing),
              ],
            )
          : head,
    );
  }
}

/// Sekme ekranı başlığı ("Fırsatlar", "BUAN"): 30 px, güvenli alan + 12.
class TabScreenHeader extends StatelessWidget {
  const TabScreenHeader({super.key, required this.title, this.trailing = const []});

  final String title;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.fromSTEB(20, MediaQuery.paddingOf(context).top + 12, 16, 0),
        child: Row(
          children: [
            // Sağdaki düğmelerle dar kalınca başlık tek satırda kalır, sığmazsa küçülür ("Fırsatla|r" olmaz).
            Expanded(
              child: Semantics(
                header: true,
                namesRoute: namesRouteOf(context),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(title, maxLines: 1, style: AppTypography.screenTitle.copyWith(color: context.palette.ink)),
                ),
              ),
            ),
            for (final t in trailing) ...[const SizedBox(width: 8), t],
          ],
        ),
      );
}

/// Sayfa altındaki yapışkan CTA alanı (detay ekranları).
class StickyBottomBar extends StatelessWidget {
  const StickyBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: p.sf, border: Border(top: BorderSide(color: p.line))),
      child: child,
    );
  }
}
