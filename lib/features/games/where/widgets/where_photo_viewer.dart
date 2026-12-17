import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';

/// Fotoğrafın büyük hâli: koyu zeminde bütün görünür, iki parmakla 4 kata dek yakınlaşır; sağ üstte Kapat (geri tuşu da
/// kapatır). Kahraman geçişiyle karttaki yerinden büyür, kapanınca oraya döner.
class WherePhotoViewer extends StatelessWidget {
  const WherePhotoViewer({super.key, required this.heroTag, required this.image, this.detail, this.aspectRatio});

  final Object heroTag;

  /// Karttaki (yüklü) görsel: geçişte hemen görünür.
  final ImageProvider image;

  /// Yakınlaşınca keskin kalsın diye daha büyük çözülen kopya; yüklenince küçüğün üstüne biner.
  final ImageProvider? detail;

  /// Görselin en/boy oranı (bilinmiyorsa kutu ekranı doldurur, görsel sığdırılır).
  final double? aspectRatio;

  static Future<void> open(
    BuildContext context, {
    required Object heroTag,
    required ImageProvider image,
    ImageProvider? detail,
    double? aspectRatio,
  }) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 280),
        reverseTransitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) =>
            WherePhotoViewer(heroTag: heroTag, image: image, detail: detail, aspectRatio: aspectRatio),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final pad = MediaQuery.paddingOf(context);
    final fit = aspectRatio == null ? BoxFit.contain : BoxFit.cover;
    Widget picture = Stack(
      fit: StackFit.expand,
      children: [
        Image(image: image, fit: fit, excludeFromSemantics: true),
        if (detail case final detail?)
          Image(
            image: detail,
            fit: fit,
            excludeFromSemantics: true,
            frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: sync || MediaQuery.disableAnimationsOf(context) ? Duration.zero : AppDurations.fast,
              child: child,
            ),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
      ],
    );
    picture = Hero(tag: heroTag, child: picture);
    picture = aspectRatio == null
        ? SizedBox.expand(child: picture)
        : Center(
            child: AspectRatio(aspectRatio: aspectRatio!, child: picture),
          );
    final close = context.touchTarget;
    return Material(
      color: p.night,
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              image: true,
              label: l.gameWherePhotoLabel,
              child: InteractiveViewer(minScale: 1, maxScale: 4, child: picture),
            ),
          ),
          PositionedDirectional(
            top: pad.top + 8,
            end: 8,
            child: AppIconButton(
              icon: AppIcons.close,
              semanticLabel: l.gameWherePhotoClose,
              onPressed: () => Navigator.of(context).maybePop(),
              background: p.onNight.withValues(alpha: .16),
              color: p.onNight,
              size: close,
              iconSize: close * .45,
            ),
          ),
        ],
      ),
    );
  }
}
