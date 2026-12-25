import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/content/slider_paths.dart';
import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/places/place.dart';
import '../../../data/repositories/place_repository.dart';
import '../../../l10n/l10n.dart';
import '../../content/widgets/page_top_slider.dart';
import '../../events/widgets/discover_palette.dart';
import '../../places/utils/directions.dart';
import '../location/location_provider.dart';
import '../utils/map_art.dart';
import '../view_model/nearby_places_view_model.dart';
import '../widgets/nearby_places_sheet.dart';

/// Gençlik Merkezleri listesi (Keşfet sekmesi içinde; Keşfet'teki "Gençlik Merkezleri" kısayolu). Tüm gençlik
/// merkezleri yakından uzağa; konum yoksa Bursa merkezine göre sıralanır ve nedeni söylenir. Her merkez bir kart:
/// kapak fotoğrafı (yoksa kategori çizimi), tam ad, ilçe ve mesafe. Dokununca yer detayı.
class YouthCentersView extends StatelessWidget {
  const YouthCentersView({super.key});

  static const _location = GeolocatorLocationProvider();

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => NearbyPlacesViewModel(sl<PlaceRepository>(), _location, only: NearbyPlacesViewModel.isYouthCenter)..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<NearbyPlacesViewModel>();
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom + 16;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.mapYouthCentersTitle, titleSize: 28),
          Expanded(
            child: ViewStateBuilder<List<NearbyPlace>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const _Skeleton(),
              empty: (_) => EmptyState(title: l.mapYouthCentersEmptyTitle, message: l.mapYouthCentersEmptyMessage),
              builder: (context, items, {required offline}) => RefreshIndicator(
                onRefresh: vm.load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 6, 20, bottom),
                  children: [
                    // Sitede gençlik merkezleri Tesisler sayfasındadır.
                    const PageTopSlider(SliderPaths.facilities, margin: EdgeInsets.only(bottom: 12)),
                    if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                    Text(l.mapYouthCentersSummary(items.length), style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
                    if (vm.usingFallback) ...[
                      const SizedBox(height: 12),
                      NearbyFallbackNote(status: vm.locationStatus!, onSettings: vm.openLocationSettings),
                    ],
                    for (final item in items) ...[const SizedBox(height: 12), _CenterCard(item: item)],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Merkez kartı: 76 px kapak · ad (iki satıra kadar) · ilçe · mesafe rozeti.
class _CenterCard extends StatelessWidget {
  const _CenterCard({required this.item});

  final NearbyPlace item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final place = item.place;
    final distance = formatDistance(context, item.distanceMeters);
    final where = place.district.isNotEmpty ? '${place.district} · Bursa' : place.categoryLabel;
    void open() => context.push(Routes.place(place.id));
    return Semantics(
      button: true,
      label: [place.name, where, distance].where((s) => s.isNotEmpty).join(', '),
      // Alt ağaç dışarıda kaldığından dokunma eylemi buradan verilir; yoksa ekran okuyucu kartı açamaz (WCAG 4.1.2).
      onTap: open,
      excludeSemantics: true,
      child: Material(
        color: p.sf,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                _Cover(place: place),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(15, weight: FontWeight.w900, height: 1.25, color: p.ink),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (where.isNotEmpty) ...[
                            AppIcon(AppIcons.pin, size: 14, color: p.mut),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(9)),
                            child: Text(distance, style: AppTypography.number(12, weight: FontWeight.w800, color: p.teal)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kapak fotoğrafı; adres yoksa ya da yüklenemezse kategori çizimi (haritadaki iğneyle aynı dil).
class _Cover extends StatelessWidget {
  const _Cover({required this.place});

  final PlaceSummary place;

  static const _size = 76.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final art = CategoryArtTile(MapArt.place(place.icon, place.name), color: paletteColor(p, place.tone), size: _size, radius: 16);
    final url = place.imageUrl;
    if (url == null) return art;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: CachedNetworkImage(
        imageUrl: url,
        width: _size,
        height: _size,
        fit: BoxFit.cover,
        memCacheWidth: imageCacheWidth(context, width: _size),
        placeholder: (_, _) => art,
        errorWidget: (_, _, _) => art,
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const SkeletonBox(width: 200, height: 14),
        for (var i = 0; i < 6; i++) const Padding(padding: EdgeInsets.only(top: 12), child: SkeletonBox(height: 96, radius: AppRadii.lg)),
      ],
    ),
  );
}
