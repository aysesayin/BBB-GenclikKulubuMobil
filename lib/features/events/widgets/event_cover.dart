import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import 'discover_palette.dart';
import 'events_icons.dart';

/// G2 kapak (270 px). Görsel adresi ([url]) ya da uygulama içi fotoğraf ([photo], branş fotoğrafı) varsa fotoğraflı
/// kapak: üstte düğmeler, altta [overlay] okunsun diye koyu geçişler. İkisi de yoksa çizim: "mountain" → tasarımdaki
/// dağ sahnesi, diğerleri → ton zemin + ince halkalar + soluk büyük ikon + yuvarlak ikon rozeti. Canlıda çizim ve
/// gömülü fotoğraf yerine kurum logosu ([BrandPlaceholder], ortak karar 0048): kapak yokken ve yüklenirken.
class EventCover extends StatelessWidget {
  const EventCover({
    super.key,
    required this.cover,
    required this.icon,
    required this.tone,
    this.url,
    this.height = 270,
    this.iconPath,
    this.photo,
    this.overlay,
  });

  final String cover, icon, tone;
  final String? url;
  final double height;

  /// [icon] anahtarı yerine doğrudan ikon yolu (ör. spor dalının ikonu).
  final String? iconPath;

  /// Uygulama içi fotoğrafın asset yolu (`SportPhotos`); [url] varken o yüklenirken yer tutar.
  final String? photo;

  /// Fotoğraflı kapağın üstündeki öğeler (`Positioned`; ör. branş etiketi ve tesis kartı).
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final photoCover = url != null || photo != null;
    final cacheWidth = imageCacheWidth(context, height: height);
    final generic = _GenericCover(icon: iconPath ?? EventIcons.forKey(icon), tone: tone, badge: !photoCover);
    final art = switch (cover) {
      _ when ApiConfig.isLive => const BrandPlaceholder(logoSize: 72),
      _ when photo != null => Image.asset(photo!, fit: BoxFit.cover, cacheWidth: cacheWidth, errorBuilder: (_, _, _) => generic),
      'mountain' => ColoredBox(color: p.primary, child: SvgArt(_mountain(p), fit: BoxFit.cover)),
      _ => generic,
    };
    final image = url == null
        ? art
        : CachedNetworkImage(
            imageUrl: url!,
            fit: BoxFit.cover,
            memCacheWidth: cacheWidth,
            placeholder: (_, _) => art,
            errorWidget: (_, _, _) => art,
          );
    if (!photoCover) return SizedBox(height: height, width: double.infinity, child: art);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          // Üstte düğmelerin, altta etiket ve kartın arkası koyulaşır (fotoğraf ne olursa olsun okunsun).
          const Align(alignment: Alignment.topCenter, child: _Shade(height: 96, top: true, opacity: .38)),
          const Align(alignment: Alignment.bottomCenter, child: _Shade(height: 140, top: false, opacity: .55)),
          ?overlay,
        ],
      ),
    );
  }

  static String _mountain(AppPalette p) => '<svg viewBox="0 0 393 270" preserveAspectRatio="xMidYMid slice">'
      '<circle cx="300" cy="80" r="34" fill="${p.cta.hex}"/>'
      '<path d="M-20 270 L100 110 L170 190 L250 90 L420 270 Z" fill="${p.grnT.hex}"/>'
      '<path d="M220 130 L250 90 L280 130 Z" fill="${p.paper.hex}"/>'
      '<path d="M-20 270 L60 200 L140 250 L230 180 L420 270 Z" fill="${p.secondary.hex}"/>'
      '<path d="M60 270 q10-40 20 0M90 270 q12-50 24 0M300 270 q10-40 20 0" fill="${p.grnT.hex}"/></svg>';
}

/// Fotoğrafın üst ya da alt kenarında saydama inen koyu geçiş.
class _Shade extends StatelessWidget {
  const _Shade({required this.height, required this.top, required this.opacity});

  final double height, opacity;
  final bool top;

  @override
  Widget build(BuildContext context) {
    final dark = Colors.black.withValues(alpha: opacity);
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: top ? [dark, dark.withValues(alpha: 0)] : [dark.withValues(alpha: 0), dark],
            ),
          ),
        ),
      ),
    );
  }
}

class _GenericCover extends StatelessWidget {
  const _GenericCover({required this.icon, required this.tone, this.badge = true});

  /// İkon yolu.
  final String icon;
  final String tone;

  /// Sol alttaki yuvarlak ikon rozeti (fotoğraflı kapağın yedeğiyken etiketle çakışmasın diye yok).
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = paletteColor(p, tone);
    final rings = '<svg viewBox="0 0 393 270" preserveAspectRatio="xMaxYMin slice">'
        '${[70, 120, 170, 220].map((r) => '<circle cx="345" cy="38" r="$r" fill="none" stroke="${p.paper.hex}" '
            'stroke-opacity=".28" stroke-width="1.5"/>').join()}</svg>';
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, Color.lerp(base, p.onTile, .10)!],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(child: SvgArt(rings, fit: BoxFit.cover)),
          // Soluk büyük ikon sağ alttan taşar; net rozet sol altta, sayfanın üstüne binen kenarın hemen üstünde.
          PositionedDirectional(
            end: -34,
            bottom: 18,
            child: Transform.rotate(
              angle: -.2,
              child: AppIcon(icon, size: 200, color: p.onTile.withValues(alpha: .09), strokeWidth: 1.3),
            ),
          ),
          if (badge) PositionedDirectional(
            start: 20,
            bottom: 48,
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: p.paper,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: p.onTile.withValues(alpha: .12), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              alignment: Alignment.center,
              child: AppIcon(icon, size: 34, color: p.onTile, strokeWidth: 2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kapak üstündeki yarı saydam beyaz 48 px (AppSpacing.minTouch) yuvarlak buton (geri / paylaş / favori).
class CoverIconButton extends StatelessWidget {
  const CoverIconButton({super.key, required this.icon, required this.semanticLabel, required this.onPressed, this.color, this.iconSize = 22, this.fill});

  final String icon, semanticLabel;
  final VoidCallback onPressed;
  final Color? color, fill;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onPressed,
      scale: PressScale.small,
      circle: true,
      semanticLabel: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.paper.withValues(alpha: .92), shape: BoxShape.circle),
        child: SizedBox.square(
          dimension: AppSpacing.minTouch,
          child: Center(child: AppIcon(icon, size: iconSize, color: color ?? p.onTile, strokeWidth: 2.4, fill: fill)),
        ),
      ),
    );
  }
}
