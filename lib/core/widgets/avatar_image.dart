import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Kişi dairesinin içi: [url] varsa profil görseli; yoksa, yüklenirken ve yüklenemezse [fallback] (baş harf). Görsel
/// süslemedir, ekran okuyucu kişinin adını satırdan okur.
class AvatarImage extends StatelessWidget {
  const AvatarImage({super.key, required this.url, required this.size, required this.fallback});

  final String? url;
  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    if (url == null || url.isEmpty) return fallback;
    return ExcludeSemantics(
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          memCacheWidth: (2 * size * MediaQuery.devicePixelRatioOf(context)).round(),
          placeholder: (_, _) => Center(child: fallback),
          errorWidget: (_, _, _) => Center(child: fallback),
        ),
      ),
    );
  }
}
