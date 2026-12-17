import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';

/// Tur fotoğrafı: yüklenirken parıltılı iskelet, yüklenemezse açık bir "Tekrar dene"; yüklenince dokununca büyük açılır
/// ([WherePhotoViewer], kahraman geçişiyle).
class WherePhoto extends StatefulWidget {
  const WherePhoto({super.key, required this.url, required this.heroTag, this.height = 150});

  final String url;

  /// Turdan tura farklı olmalı (geçişte eski ve yeni kart bir an birlikte durur).
  final Object heroTag;
  final double height;

  @override
  State<WherePhoto> createState() => _WherePhotoState();
}

class _WherePhotoState extends State<WherePhoto> {
  ImageProvider? _thumb;
  int _cacheWidth = 0;

  /// Yeniden denemede artar: görsel yeni bir öğe olarak baştan istenir.
  int _attempt = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final w = imageCacheWidth(context, height: widget.height);
    if (_thumb == null || w != _cacheWidth) _setThumb(w);
  }

  @override
  void didUpdateWidget(WherePhoto old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _setThumb(_cacheWidth);
  }

  void _setThumb(int width) {
    _cacheWidth = width;
    _thumb = ResizeImage.resizeIfNeeded(width, null, CachedNetworkImageProvider(widget.url));
  }

  /// Başarısız yükleme görsel önbelleğinde kalır: silinmezse yeni deneme aynı hatayı hemen döndürür.
  Future<void> _retry() async {
    await _thumb?.evict();
    if (!mounted) return;
    setState(() => _attempt++);
  }

  void _open() {
    final thumb = _thumb;
    if (thumb == null) return;
    // Yüklü görselin oranı: büyük görünümde kahraman kutusu fotoğrafın tam boyuna uzar (kırpıktan bütüne).
    double? aspect;
    final stream = thumb.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener((info, _) {
      if (info.image.height > 0) aspect = info.image.width / info.image.height;
      info.dispose();
    });
    stream
      ..addListener(listener)
      ..removeListener(listener);
    final size = MediaQuery.sizeOf(context);
    final detail = ResizeImage.resizeIfNeeded(
      (size.longestSide * MediaQuery.devicePixelRatioOf(context) * 1.5).round(),
      null,
      CachedNetworkImageProvider(widget.url),
    );
    WherePhotoViewer.open(context, heroTag: widget.heroTag, image: thumb, detail: detail, aspectRatio: aspect);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Image(
      key: ValueKey(_attempt),
      image: _thumb!,
      height: widget.height,
      width: double.infinity,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => _PhotoError(minHeight: widget.height, onRetry: _retry),
      frameBuilder: (context, child, frame, sync) {
        if (frame == null) {
          return Shimmer(child: SkeletonBox(height: widget.height, radius: 0));
        }
        Widget photo = Hero(tag: widget.heroTag, child: child);
        if (!sync && !reduce) {
          photo = TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: AppDurations.fast,
            builder: (_, v, c) => Opacity(opacity: v, child: c),
            child: photo,
          );
        }
        return Pressable(
          onTap: _open,
          semanticLabel: l.gameWherePhotoLabel,
          child: Semantics(
            hint: l.gameWherePhotoOpenHint,
            child: Stack(
              children: [
                photo,
                // Büyütülebildiğini gösteren küçük rozet.
                PositionedDirectional(
                  end: 8,
                  bottom: 8,
                  child: ExcludeSemantics(
                    child: Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.sf.withValues(alpha: .92),
                        shape: BoxShape.circle,
                        border: Border.all(color: p.line),
                      ),
                      child: AppIcon(AppIcons.search, size: 16, color: p.ink, strokeWidth: 2.4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Fotoğraf yüklenemedi: simge, kısa açıklama ve "Tekrar dene" (büyük yazıda kutu uzar).
class _PhotoError extends StatelessWidget {
  const _PhotoError({required this.minHeight, required this.onRetry});

  final double minHeight;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      container: true,
      liveRegion: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight, minWidth: double.infinity),
        child: ColoredBox(
          color: p.sf2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(AppIcons.camera, size: 26, color: p.mut),
                const SizedBox(height: 6),
                Text(
                  l.gameWherePhotoError,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut, height: 1.3),
                ),
                const SizedBox(height: 8),
                AppButton.outline(
                  label: l.commonRetry,
                  icon: AppIcons.refresh,
                  size: AppButtonSize.small,
                  expand: false,
                  onPressed: onRetry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
        pageBuilder: (_, _, _) => WherePhotoViewer(heroTag: heroTag, image: image, detail: detail, aspectRatio: aspectRatio),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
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
    picture = aspectRatio == null ? SizedBox.expand(child: picture) : Center(child: AspectRatio(aspectRatio: aspectRatio!, child: picture));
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
