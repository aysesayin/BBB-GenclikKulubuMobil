import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/place_repository.dart';
import '../../../l10n/l10n.dart';
import '../../services/widgets/services_icons.dart';
import '../view_model/facility_photo_view_model.dart';

/// Fotoğraflı kapağın alt şeridi: solda branş etiketi, sağda tesis kartı (tesis fotoğrafı + adı; dokununca tesis
/// sayfası). Sayfanın yuvarlak kenarı kapağın son 28 px'ini örter: şerit onun hemen üstünde.
class CoverOverlay extends StatelessWidget {
  const CoverOverlay({super.key, required this.sport, required this.placeName, this.placeId, this.onPlace});

  /// Spor dalı slug'ı (`sporDaliSlug`); tanınmazsa etiket çizilmez.
  final String sport;
  final String placeName;
  final String? placeId;
  final VoidCallback? onPlace;

  @override
  Widget build(BuildContext context) {
    final name = sport.isEmpty ? '' : context.l10n.coverSportName(sport.replaceAll('-', '_'));
    return PositionedDirectional(
      start: 16,
      end: 12,
      bottom: 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: name.isEmpty
                ? const SizedBox.shrink()
                : Align(
                    alignment: AlignmentDirectional.bottomStart,
                    child: _SportPill(sport: sport, name: name),
                  ),
          ),
          if (placeName.isNotEmpty) ...[
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: placeId == null
                  ? _FacilityCard(name: placeName, onTap: onPlace)
                  : ChangeNotifierProvider(
                      key: ValueKey('facility-photo-$placeId'),
                      create: (_) => FacilityPhotoViewModel(sl<PlaceRepository>(), placeId!)..load(),
                      child: Consumer<FacilityPhotoViewModel>(
                        builder: (_, vm, _) => _FacilityCard(name: placeName, url: vm.url, onTap: onPlace),
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SportPill extends StatelessWidget {
  const _SportPill({required this.sport, required this.name});

  final String sport, name;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(5, 5, 12, 5),
      decoration: BoxDecoration(
        color: p.paper.withValues(alpha: .95),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: p.cta, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: AppIcon(SvcIcons.of(sport), size: 14, color: p.onCta, strokeWidth: 2.4),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.onTile),
            ),
          ),
        ],
      ),
    );
  }
}

class _FacilityCard extends StatelessWidget {
  const _FacilityCard({required this.name, this.url, this.onTap});

  final String name;

  /// Tesis fotoğrafı; yoksa tesis ikonu.
  final String? url;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final url = this.url;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final icon = ColoredBox(
      color: p.onTile.withValues(alpha: .08),
      child: Center(child: AppIcon(AppIcons.building, size: 20, color: p.onTile.withValues(alpha: .55), strokeWidth: 2)),
    );
    final card = Container(
      padding: const EdgeInsetsDirectional.fromSTEB(5, 5, 10, 5),
      decoration: BoxDecoration(
        color: p.paper.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .22), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox.square(
              dimension: 42,
              child: url == null
                  ? icon
                  : CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      memCacheWidth: (42 * dpr).round(),
                      placeholder: (_, _) => icon,
                      errorWidget: (_, _, _) => icon,
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Soluk etiket beyaz kartta okunmuyordu: düz renk (WCAG 1.4.3).
                Text(
                  l.coverFacility,
                  style: AppTypography.body(10, weight: FontWeight.w700, color: p.onTile),
                ),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(11.5, weight: FontWeight.w800, height: 1.2, color: p.onTile),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return card;
    return Pressable(
      onTap: onTap,
      scale: PressScale.small,
      borderRadius: BorderRadius.circular(14),
      semanticLabel: l.coverFacilitySemantics(name),
      child: ExcludeSemantics(child: card),
    );
  }
}
