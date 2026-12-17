import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/map/map_pin.dart';
import '../../../l10n/l10n.dart';
import '../utils/pin_clustering.dart';
import 'map_markers.dart';

/// flutter_map + OSM karoları + kümelenmiş pinler + kullanıcı konumu + yakınlaştır / uzaklaştır düğmeleri.
/// Koyu temada karolar ters çevrilip palet zeminiyle karartılır (HaritaKoyu).
class MapCanvas extends StatelessWidget {
  const MapCanvas({
    super.key,
    required this.controller,
    required this.pins,
    required this.selectedId,
    required this.userLocation,
    required this.colorOf,
    required this.artOf,
    required this.onPin,
    required this.onBackgroundTap,
    required this.onCameraChanged,
    required this.onReady,
    this.initialCenter = bursaCenter,
  });

  final MapController controller;
  final List<MapPin> pins;
  final String? selectedId;
  final LatLng? userLocation;
  final Color Function(MapPin) colorOf;

  /// İğnedeki renkli çizimin [CategoryArt] anahtarı.
  final String Function(MapPin) artOf;
  final ValueChanged<MapPin> onPin;
  final VoidCallback onBackgroundTap;
  final ValueChanged<MapCamera> onCameraChanged;
  final VoidCallback onReady;
  final LatLng initialCenter;

  static const _minZoom = 8.0, _maxZoom = 18.0;

  /// Koyu mod: renkleri ters çevirip tonu 180° döndürür (flutter_map `darkModeTileBuilder` matrisi).
  static const darkTileMatrix = _darkMatrix;
  static const _darkMatrix = <double>[
    0.574, -1.43, -0.144, 0, 255, //
    -0.426, -0.43, -0.144, 0, 255, //
    -0.426, -1.43, 0.856, 0, 255, //
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget tiles = TileLayer(
      urlTemplate: ApiConfig.mapTileUrlTemplate,
      userAgentPackageName: ApiConfig.mapUserAgentPackage,
      maxZoom: _maxZoom,
    );
    if (p.isDark) tiles = ColorFiltered(colorFilter: const ColorFilter.matrix(_darkMatrix), child: tiles);
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: initialCenter,
        initialZoom: 13,
        minZoom: _minZoom,
        maxZoom: _maxZoom,
        backgroundColor: p.mapLand,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onTap: (_, _) => onBackgroundTap(),
        onPositionChanged: (camera, _) => onCameraChanged(camera),
        onMapReady: onReady,
      ),
      children: [
        tiles,
        // Karoları paletle uyumlu hale getiren ince örtü (koyuda belirgin karartma).
        IgnorePointer(child: ColoredBox(color: p.mapLand.withValues(alpha: p.isDark ? .35 : .12), child: const SizedBox.expand())),
        if (userLocation != null)
          MarkerLayer(markers: [Marker(point: userLocation!, width: 44, height: 44, child: const Center(child: UserLocationDot()))]),
        _ClusteredPins(pins: pins, selectedId: selectedId, colorOf: colorOf, artOf: artOf, onPin: onPin, controller: controller),
        _ZoomButtons(controller: controller, minZoom: _minZoom, maxZoom: _maxZoom),
      ],
    );
  }
}

/// Sağ ortada + / − düğmeleri: iki parmakla büyütemeyen, klavye ya da ekran okuyucu kullanan kişi de haritayı
/// yakınlaştırabilir (WCAG 2.5.1, 2.1.1).
class _ZoomButtons extends StatelessWidget {
  const _ZoomButtons({required this.controller, required this.minZoom, required this.maxZoom});

  final MapController controller;
  final double minZoom, maxZoom;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final camera = MapCamera.of(context);
    void zoom(double by) => controller.move(camera.center, (camera.zoom + by).clamp(minZoom, maxZoom));
    Widget button(String icon, String label, double by, bool enabled) => AppIconButton(
      icon: icon,
      semanticLabel: label,
      size: 44,
      background: p.sf,
      color: p.ink,
      shadow: true,
      onPressed: enabled ? () => zoom(by) : null,
    );
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            button(AppIcons.plus, l.a11yZoomIn, 1, camera.zoom < maxZoom),
            const SizedBox(height: 8),
            button(AppIcons.minus, l.a11yZoomOut, -1, camera.zoom > minZoom),
          ],
        ),
      ),
    );
  }
}

class _ClusteredPins extends StatefulWidget {
  const _ClusteredPins({
    required this.pins,
    required this.selectedId,
    required this.colorOf,
    required this.artOf,
    required this.onPin,
    required this.controller,
  });

  final List<MapPin> pins;
  final String? selectedId;
  final Color Function(MapPin) colorOf;
  final String Function(MapPin) artOf;
  final ValueChanged<MapPin> onPin;
  final MapController controller;

  @override
  State<_ClusteredPins> createState() => _ClusteredPinsState();
}

class _ClusteredPinsState extends State<_ClusteredPins> {
  // MapCamera.of her kaydırma/yakınlaştırma karesinde build'i tetikler; kümeler ise yalnız tam sayı zoom'a
  // ve pin girdilerine bağlı (görünür alana değil). Aynı katman örneği dönünce Flutter pin alt ağaçlarını
  // atlar, MarkerLayer da izdüşüm önbelleğini korur.
  MarkerLayer? _layer;
  double? _layerZoom;

  LatLng _pos(MapPin p) => LatLng(p.lat, p.lng);

  @override
  void didUpdateWidget(_ClusteredPins oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Üst yeniden çizim = yeni pin listesi/seçim/renk/geri çağrı → yeniden kümele.
    _layer = null;
  }

  void _zoomInto(PinCluster<MapPin> c) {
    final camera = MapCamera.of(context);
    final points = c.positions(_pos);
    final sameSpot = points.every((pt) => pt == points.first);
    if (sameSpot || camera.zoom >= 16) {
      widget.onPin(c.first); // aynı noktadaki pinler açılamaz → ilkini önizle
      return;
    }
    widget.controller.fitCamera(CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(96), maxZoom: 17));
  }

  @override
  Widget build(BuildContext context) {
    final zoom = MapCamera.of(context).zoom.floorToDouble();
    final cached = _layer;
    if (cached != null && zoom == _layerZoom) return cached;
    final selectedId = widget.selectedId;
    final selected = widget.pins.where((p) => p.id == selectedId).toList();
    final others = widget.pins.where((p) => p.id != selectedId);
    // Hücre iğne genişliğine yakın: yalnız üst üste binecek iğneler birleşir (64 px'te şehir ölçeğinde tesislerin çoğu
    // "+N" balonunda kalıyor, harita boş görünüyordu).
    final clusters = clusterByGrid(others, position: _pos, zoom: zoom, cellSize: 44);
    final markers = <Marker>[
      for (final c in clusters)
        if (c.isCluster)
          Marker(
            point: c.center,
            width: 56,
            height: 56,
            child: Center(child: ClusterBubble(count: c.count, onTap: () => _zoomInto(c))),
          )
        else
          _pinMarker(c.first, selected: false),
      // Seçili pin hiç kümelenmez ve en üstte çizilir.
      for (final s in selected) _pinMarker(s, selected: true),
    ];
    _layerZoom = zoom;
    return _layer = MarkerLayer(markers: markers);
  }

  Marker _pinMarker(MapPin pin, {required bool selected}) => Marker(
        key: ValueKey(pin.id),
        point: _pos(pin),
        width: kPinBox,
        height: kPinBox,
        alignment: Alignment.topCenter,
        child: TeardropPin(
          color: widget.colorOf(pin),
          art: widget.artOf(pin),
          label: pin.name,
          selected: selected,
          onTap: () => widget.onPin(pin),
        ),
      );
}
