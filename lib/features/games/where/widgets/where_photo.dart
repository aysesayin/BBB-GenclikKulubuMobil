import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import 'where_photo_parts.dart';
import 'where_photo_viewer.dart';

export 'where_photo_parts.dart' show WherePhotoCaption, WherePhotoFallback;
export 'where_photo_viewer.dart';

/// Tur fotoğrafı: yüklenirken parıltılı iskelet, yüklenemezse sade bir yedek kart ("Tekrar dene"); yüklenince dokununca
/// büyük açılır ([WherePhotoViewer], kahraman geçişiyle). [caption] (soru, ipucu) fotoğrafın altına koyu geçişli
/// karartmanın üstüne yazılır; büyük yazıda kutu en az [height] kalır, gerekirse uzar.
class WherePhoto extends StatefulWidget {
  const WherePhoto({super.key, required this.url, required this.heroTag, this.height = 150, this.caption});

  final String url;

  /// Turdan tura farklı olmalı (geçişte eski ve yeni kart bir an birlikte durur).
  final Object heroTag;

  /// Fotoğraf alanının en küçük yüksekliği.
  final double height;

  /// Fotoğrafın altındaki açık renkli yazı (koyu karartma üstünde). Yazı rengini [WherePhotoCaption.colorOf] verir.
  final Widget? caption;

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
    final l = context.l10n;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Image(
      key: ValueKey(_attempt),
      image: _thumb!,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => WherePhotoFallback(minHeight: widget.height, caption: widget.caption, onRetry: _retry),
      frameBuilder: (context, child, frame, sync) {
        if (frame == null) {
          return _Framed(
            height: widget.height,
            caption: widget.caption,
            photo: Shimmer(child: SkeletonBox(height: widget.height, radius: 0)),
          );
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
        return _Framed(
          height: widget.height,
          caption: widget.caption,
          zoomBadge: true,
          photo: Pressable(
            onTap: _open,
            semanticLabel: l.gameWherePhotoLabel,
            child: Semantics(hint: l.gameWherePhotoOpenHint, child: photo),
          ),
        );
      },
    );
  }
}

/// Fotoğraf + (varsa) karartmalı yazı. Kutu en az [height]; yazı daha uzunsa yazıya göre uzar, fotoğraf arkada dolar.
class _Framed extends StatelessWidget {
  const _Framed({required this.height, required this.photo, this.caption, this.zoomBadge = false});

  final double height;
  final Widget photo;
  final Widget? caption;

  /// Sağ üstte "büyütülebilir" rozeti (fotoğraf yüklenince).
  final bool zoomBadge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = caption;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height, minWidth: double.infinity),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned.fill(child: photo),
          if (zoomBadge)
            PositionedDirectional(
              end: 10,
              top: 10,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.night.withValues(alpha: .55),
                      shape: BoxShape.circle,
                      border: Border.all(color: p.onNight.withValues(alpha: .5)),
                    ),
                    child: AppIcon(AppIcons.search, size: 16, color: p.onNight, strokeWidth: 2.4),
                  ),
                ),
              ),
            ),
          if (text != null) SizedBox(width: double.infinity, child: WherePhotoCaption(child: text)),
        ],
      ),
    );
  }
}
