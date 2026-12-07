import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../../map/widgets/map_markers.dart';
import '../where_scoring.dart';

/// "Nerede Bu?" haritası: Bursa'ya odaklı açılır, dokununca iğne düşer/taşınır. Cevaptan sonra doğru konum,
/// aradaki çizgi gösterilir ve kamera ikisini kapsar. Yeni turda kamera başa döner.
class WhereMap extends StatefulWidget {
  const WhereMap({
    super.key,
    required this.round,
    required this.guess,
    required this.answer,
    required this.answerLabel,
    required this.onTap,
    this.showTiles = true,
  });

  /// Tur sırası: değişince kamera Bursa odağına döner.
  final int round;
  final LatLng? guess;

  /// null → cevap henüz açılmadı (dokunuşlar iğne bırakır).
  final LatLng? answer;
  final String answerLabel;
  final ValueChanged<LatLng> onTap;

  /// Testte false: karolar ağa gitmez.
  final bool showTiles;

  @override
  State<WhereMap> createState() => _WhereMapState();
}

class _WhereMapState extends State<WhereMap> {
  final _controller = MapController();
  bool _ready = false;

  /// Koyu mod: karoları ters çevirip tonu döndürür (harita ekranıyla aynı matris).
  static const _darkMatrix = <double>[
    0.574, -1.43, -0.144, 0, 255, //
    -0.426, -0.43, -0.144, 0, 255, //
    -0.426, -1.43, 0.856, 0, 255, //
    0, 0, 0, 1, 0,
  ];

  @override
  void didUpdateWidget(WhereMap old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    if (widget.round != old.round) {
      _controller.move(WhereMapArea.center, WhereMapArea.initialZoom);
    } else if (widget.answer != null && old.answer == null && widget.guess != null) {
      final points = [widget.guess!, widget.answer!];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.fitCamera(CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(72), maxZoom: 15));
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _zoom(double delta) {
    if (!_ready) return;
    final cam = _controller.camera;
    _controller.move(cam.center, (cam.zoom + delta).clamp(WhereMapArea.minZoom, WhereMapArea.maxZoom));
  }

  void _tap(LatLng point) {
    if (widget.answer != null) return;
    Haptics.selection();
    widget.onTap(point);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final guess = widget.guess;
    final answer = widget.answer;
    Widget? tiles;
    if (widget.showTiles) {
      tiles = TileLayer(
        urlTemplate: ApiConfig.mapTileUrlTemplate,
        userAgentPackageName: ApiConfig.mapUserAgentPackage,
        maxZoom: WhereMapArea.maxZoom,
      );
      if (p.isDark) tiles = ColorFiltered(colorFilter: const ColorFilter.matrix(_darkMatrix), child: tiles);
    }
    final map = FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: WhereMapArea.center,
        initialZoom: WhereMapArea.initialZoom,
        minZoom: WhereMapArea.minZoom,
        maxZoom: WhereMapArea.maxZoom,
        cameraConstraint: CameraConstraint.containCenter(bounds: WhereMapArea.bounds),
        backgroundColor: p.mapLand,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onTap: (_, point) => _tap(point),
        onMapReady: () => _ready = true,
      ),
      children: [
        ?tiles,
        IgnorePointer(child: ColoredBox(color: p.mapLand.withValues(alpha: p.isDark ? .35 : .12), child: const SizedBox.expand())),
        if (guess != null && answer != null)
          PolylineLayer(
            polylines: [
              Polyline(points: [guess, answer], color: p.ink, strokeWidth: 3, pattern: const StrokePattern.dotted(spacingFactor: 2)),
            ],
          ),
        MarkerLayer(
          markers: [
            if (guess != null) _pin(guess, color: p.primary, icon: AppIcons.user, label: l.gameWhereGuessPin),
            if (answer != null) _pin(answer, color: p.success, icon: AppIcons.check, label: widget.answerLabel),
          ],
        ),
      ],
    );
    final zoomSize = context.easyMode ? 56.0 : 44.0;
    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            container: true,
            label: l.gameWhereMapLabel,
            onTapHint: answer == null ? l.gameWhereMapTapHint : null,
            // Ekran okuyucuda çift dokunuş iğneyi görünen alanın ortasına koyar.
            onTap: answer == null ? () => _tap(_ready ? _controller.camera.center : WhereMapArea.center) : null,
            child: map,
          ),
        ),
        Positioned(
          right: 10,
          bottom: 10,
          child: Column(
            children: [
              AppIconButton(
                icon: AppIcons.plus,
                semanticLabel: l.gameWhereZoomIn,
                onPressed: () => _zoom(1),
                background: p.sf,
                color: p.ink,
                shadow: true,
                size: zoomSize,
                iconSize: zoomSize * .5,
              ),
              const SizedBox(height: 8),
              AppIconButton(
                icon: AppIcons.minus,
                semanticLabel: l.gameWhereZoomOut,
                onPressed: () => _zoom(-1),
                background: p.sf,
                color: p.ink,
                shadow: true,
                size: zoomSize,
                iconSize: zoomSize * .5,
              ),
            ],
          ),
        ),
        Positioned(
          left: 8,
          bottom: 6,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: p.sf.withValues(alpha: .8), borderRadius: BorderRadius.circular(6)),
              child: Text(
                l.mapAttribution,
                style: AppTypography.body(10, weight: FontWeight.w600, color: p.mut),
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Marker _pin(LatLng point, {required Color color, required String icon, required String label}) => Marker(
    point: point,
    width: kPinBox,
    height: kPinBox,
    alignment: Alignment.topCenter,
    child: TeardropPin(color: color, icon: icon, label: label, selected: true, onTap: () {}),
  );
}
