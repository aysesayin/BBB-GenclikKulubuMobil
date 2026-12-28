import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../map/widgets/map_canvas.dart';
import '../../map/widgets/map_markers.dart';

/// Yer detayındaki konum kartı: dokunulmayan küçük harita (yerin iğnesiyle) + adres + ilçe + "Yol tarifi al".
/// Kartın tamamı yol tarifini açar. Koordinat yoksa yalnız adres satırı çizilir.
class PlaceLocationCard extends StatelessWidget {
  const PlaceLocationCard({
    super.key,
    required this.name,
    required this.lat,
    required this.lng,
    required this.address,
    required this.district,
    required this.art,
    required this.color,
    required this.onDirections,
  });

  final String name;
  final double? lat, lng;
  final String? address;
  final String district;

  /// İğnedeki [CategoryArt] anahtarı ve iğne rengi.
  final String art;
  final Color color;
  final VoidCallback? onDirections;

  /// İğne (76 px) noktanın üstünde durur; harita yarısı ondan yüksek olsun ki iğne kesilmesin.
  static const mapHeight = 168.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final la = lat, ln = lng;
    final point = la == null || ln == null || (la == 0 && ln == 0) ? null : LatLng(la, ln);
    // Adres varsa yalnız o (ilçe zaten içinde ve üst satırda); yoksa "İlçe · Bursa".
    final trimmed = (address ?? '').trim();
    final line = trimmed.isNotEmpty ? trimmed : (district.isNotEmpty ? '$district · Bursa' : 'Bursa');
    return Semantics(
      button: onDirections != null,
      label: [l.placeLocationTitle, line, if (onDirections != null) l.placeDirections].where((s) => s.isNotEmpty).join(', '),
      // Alt ağaç dışarıda kaldığından dokunma eylemi buradan verilir; yoksa ekran okuyucu kartı açamaz (WCAG 4.1.2).
      onTap: onDirections,
      excludeSemantics: true,
      child: Material(
        color: p.bg,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onDirections,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (point != null) SizedBox(height: mapHeight, child: _MiniMap(point: point, name: name, art: art, color: color)),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(12)),
                      child: AppIcon(AppIcons.pin, size: 20, color: p.teal),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(14, weight: FontWeight.w800, height: 1.35, color: p.ink),
                      ),
                    ),
                    if (onDirections != null) ...[
                      const SizedBox(width: 10),
                      AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dokunulmayan harita önizlemesi: yer ortada, iğnesiyle; koyu temada karolar haritadaki gibi koyulaştırılır.
class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.point, required this.name, required this.art, required this.color});

  final LatLng point;
  final String name, art;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget tiles = TileLayer(urlTemplate: ApiConfig.mapTileUrlTemplate, userAgentPackageName: ApiConfig.mapUserAgentPackage);
    if (p.isDark) tiles = ColorFiltered(colorFilter: const ColorFilter.matrix(MapCanvas.darkTileMatrix), child: tiles);
    return Stack(
      children: [
        IgnorePointer(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: point,
              initialZoom: 15,
              backgroundColor: p.mapLand,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
            ),
            children: [
              tiles,
              IgnorePointer(child: ColoredBox(color: p.mapLand.withValues(alpha: p.isDark ? .35 : .12), child: const SizedBox.expand())),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: kPinBox,
                    height: kPinBox,
                    alignment: Alignment.topCenter,
                    child: TeardropPin(color: color, art: art, label: name, selected: true, onTap: null),
                  ),
                ],
              ),
            ],
          ),
        ),
        PositionedDirectional(
          end: 8,
          bottom: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            // Karoların üstünde yazı okunsun: düz zemin (WCAG 1.4.3).
            decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(6)),
            child: Text(context.l10n.mapAttribution, style: AppTypography.body(9, weight: FontWeight.w700, color: p.mut)),
          ),
        ),
      ],
    );
  }
}
