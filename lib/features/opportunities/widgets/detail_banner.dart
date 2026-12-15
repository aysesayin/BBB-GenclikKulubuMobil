import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'deal_card.dart';
import 'opp_icons.dart';
import 'opp_style.dart';

/// C2 banner'ı (1400×800 → yükseklik = genişlik / 1,75) + geri / paylaş / favori butonları.
/// Banner görseli yoksa (ya da yüklenene dek) kategoriye göre canlı sahne ([DealArt]).
class DetailBanner extends StatelessWidget {
  const DetailBanner({
    super.key,
    required this.tone,
    required this.isFavorite,
    required this.onFavorite,
    required this.onShare,
    this.imageUrl,
    this.category = '',
    this.label = '',
    this.seed = '',
  });

  final int tone;
  final String? imageUrl;

  /// Sahne için: kategori kimliği, indirim metni ve fırsat kimliği (bkz. [DealArt]).
  final String category, label, seed;
  final bool isFavorite;
  final VoidCallback onFavorite, onShare;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final glass = p.paper.withValues(alpha: .92);
    final art = DealArt(tone: tone, category: category, label: label, seed: seed, layout: DealArtLayout.banner);
    return LayoutBuilder(
      builder: (context, c) => SizedBox(
        height: (c.maxWidth / 1.75).roundToDouble(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipPath(
              clipper: const DealTicketClipper(DealArtLayout.banner),
              child: ColoredBox(color: p.tone(tone)),
            ),
            if (imageUrl case final url?)
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: imageCacheWidth(context, width: c.maxWidth),
                placeholder: (_, _) => art,
                errorWidget: (_, _, _) => art,
              )
            else
              art,
            Positioned(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  AppIconButton(
                    icon: AppIcons.back,
                    semanticLabel: l.commonBack,
                    background: glass,
                    color: p.onTile,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  AppIconButton(
                    icon: OppIcons.share,
                    semanticLabel: l.commonShare,
                    background: glass,
                    color: p.onTile,
                    iconSize: 20,
                    onPressed: onShare,
                  ),
                  const SizedBox(width: 8),
                  FavoriteButton(active: isFavorite, onTap: onFavorite, background: glass, activeColor: p.pinkT),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
