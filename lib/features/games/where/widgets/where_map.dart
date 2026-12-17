import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../../map/widgets/map_markers.dart';
import '../../widgets/frame/frame.dart';
import '../where_scoring.dart';

/// Cevap açılışının zamanlaması: kamera iki iğneyi kapsayacak biçimde kayar, çizgi tahminden cevaba uzar, doğru
/// konumun iğnesi yaylanarak belirir. Alt çubuktaki uzaklık sayacı çizgiyle aynı anda sayar.
abstract final class WhereReveal {
  /// Çizgi + iğne açılışının toplam süresi.
  static const total = Duration(milliseconds: 520);

  /// Kamera kayışı (cevapta iki iğneye, yeni turda Bursa'ya).
  static const camera = Duration(milliseconds: 280);

  /// Çizgi: 80–400 ms.
  static const line = Interval(80 / 520, 400 / 520, curve: Curves.easeOutCubic);

  /// Doğru konum iğnesi: 300–520 ms, hafif taşarak.
  static const pin = Interval(300 / 520, 1, curve: Curves.easeOutBack);

  /// Uzaklık sayacı: çizgiyle aşağı yukarı aynı anda biter.
  static const countUp = Duration(milliseconds: 400);
}

/// "Nerede Bu?" haritası: Bursa'ya odaklı açılır, dokununca iğne küçük bir sekmeyle düşer/taşınır. Cevaptan sonra
/// kamera iki iğneye kayar, aradaki çizgi kendini çizer, doğru konumun iğnesi belirir. Yeni turda kamera başa döner.
/// "Hareketi azalt" açıkken hepsi son hâliyle hemen görünür.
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

class _WhereMapState extends State<WhereMap> with TickerProviderStateMixin {
  final _controller = MapController();
  bool _ready = false;
  bool _reduce = false;

  // Denetleyiciler initState'te kurulur: tembel (late) kurulsalar, hiç dokunulmadan kapanan ekranda dispose
  // onları ağaçtan çıkmış öğe üzerinde ilk kez kurmaya kalkar.

  /// Tahmin iğnesinin düşüşü: yukarıdan iner, yere değince bir kez küçükçe sekip oturur.
  late final AnimationController _drop;
  late final Animation<double> _dropY;
  late final CurvedAnimation _dropFade;

  /// Cevap açılışı: çizgi ve doğru konum iğnesi ([WhereReveal]).
  late final AnimationController _reveal;
  late final CurvedAnimation _line, _pop;

  /// Kamera kayışı: [_from] → [_to] arası merkez ve yakınlık.
  late final AnimationController _camera;
  (LatLng, double)? _from, _to;

  /// Koyu mod: karoları ters çevirip tonu döndürür (harita ekranıyla aynı matris).
  static const _darkMatrix = <double>[
    0.574, -1.43, -0.144, 0, 255, //
    -0.426, -0.43, -0.144, 0, 255, //
    -0.426, -1.43, 0.856, 0, 255, //
    0, 0, 0, 1, 0,
  ];

  @override
  void initState() {
    super.initState();
    _drop = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);
    _dropY = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: -26.0, end: 0.0).chain(CurveTween(curve: Curves.easeInCubic)), weight: 55),
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -6.0).chain(CurveTween(curve: Curves.easeOutCubic)), weight: 22),
      TweenSequenceItem(tween: Tween(begin: -6.0, end: 0.0).chain(CurveTween(curve: Curves.easeInCubic)), weight: 23),
    ]).animate(_drop);
    _dropFade = CurvedAnimation(parent: _drop, curve: const Interval(0, .3));
    _reveal = AnimationController(vsync: this, duration: WhereReveal.total, value: widget.answer == null ? 0 : 1);
    _line = CurvedAnimation(parent: _reveal, curve: WhereReveal.line);
    _pop = CurvedAnimation(parent: _reveal, curve: WhereReveal.pin);
    _camera = AnimationController(vsync: this, duration: WhereReveal.camera)..addListener(_onCamera);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) {
      _drop.value = 1;
      if (_reveal.value > 0) _reveal.value = 1;
    }
  }

  @override
  void didUpdateWidget(WhereMap old) {
    super.didUpdateWidget(old);
    if (widget.round != old.round) {
      _reveal.value = 0;
      _afterFrame(() => _glideTo(WhereMapArea.center, WhereMapArea.initialZoom));
    }
    final guess = widget.guess;
    if (guess != null && guess != old.guess && widget.answer == null) _play(_drop);
    final answer = widget.answer;
    if (answer == null) {
      if (old.answer != null) _reveal.value = 0;
    } else if (old.answer == null) {
      _drop.value = 1;
      _play(_reveal);
      // Alt çubuk büyüyüp harita küçülebilir: kamera yeni boyuta göre bir kare sonra hesaplanır.
      if (guess != null) {
        _afterFrame(() {
          final fit = _fitBoth(guess, answer);
          if (fit != null) _glideTo(fit.$1, fit.$2);
        });
      }
    }
  }

  @override
  void dispose() {
    _dropFade.dispose();
    _line.dispose();
    _pop.dispose();
    _drop.dispose();
    _reveal.dispose();
    _camera.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Baştan oynatır; "hareketi azalt"ta doğrudan son kareye geçer.
  void _play(AnimationController c) {
    if (_reduce) {
      c.value = 1;
    } else {
      c.forward(from: 0);
    }
  }

  void _afterFrame(VoidCallback f) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _ready) f();
  });

  /// İki noktayı kapsayan merkez ve yakınlık; iğne başları noktanın üstünde durduğu için üst pay geniş.
  /// Harita çok küçükse (büyük yazı) null: kamera yerinde kalır.
  (LatLng, double)? _fitBoth(LatLng a, LatLng b) {
    final cam = _controller.camera;
    final size = cam.nonRotatedSize;
    if (size.width < 48 || size.height < 48) return null;
    final side = math.min(48.0, size.width * .15);
    final padding = EdgeInsets.fromLTRB(side, math.min(80, size.height * .4), side, math.min(24, size.height * .1));
    final fit = CameraFit.coordinates(coordinates: [a, b], padding: padding, maxZoom: 15).fit(cam);
    if (!fit.zoom.isFinite || !fit.center.latitude.isFinite || !fit.center.longitude.isFinite) return null;
    return (fit.center, fit.zoom);
  }

  void _glideTo(LatLng center, double zoom) {
    final cam = _controller.camera;
    if (_reduce) {
      _camera.stop();
      _controller.move(center, zoom);
      return;
    }
    _from = (cam.center, cam.zoom);
    _to = (center, zoom);
    _camera.forward(from: 0);
  }

  void _onCamera() {
    final (from, to) = (_from, _to);
    if (from == null || to == null || !_ready) return;
    final t = Curves.easeInOutCubic.transform(_camera.value);
    final (a, z0) = from;
    final (b, z1) = to;
    _controller.move(_lerp(a, b, t), z0 + (z1 - z0) * t);
  }

  static LatLng _lerp(LatLng a, LatLng b, double t) =>
      t >= 1 ? b : LatLng(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t);

  void _zoom(double delta) {
    if (!_ready) return;
    _camera.stop();
    final cam = _controller.camera;
    _controller.move(cam.center, (cam.zoom + delta).clamp(WhereMapArea.minZoom, WhereMapArea.maxZoom));
  }

  void _tap(LatLng point) {
    if (widget.answer != null) return;
    GameFeedback.select();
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
        // Kullanıcı haritayı kendisi kaydırırsa kamera kayışı durur.
        onPositionChanged: (_, hasGesture) {
          if (hasGesture && _camera.isAnimating) _camera.stop();
        },
        onMapReady: () => _ready = true,
      ),
      children: [
        ?tiles,
        IgnorePointer(child: ColoredBox(color: p.mapLand.withValues(alpha: p.isDark ? .35 : .12), child: const SizedBox.expand())),
        if (guess != null && answer != null)
          AnimatedBuilder(
            animation: _line,
            builder: (_, _) {
              final t = _line.value;
              if (t <= 0) return const SizedBox.shrink();
              return PolylineLayer(
                polylines: [
                  Polyline(
                    points: [guess, _lerp(guess, answer, t)],
                    color: p.ink,
                    strokeWidth: 3,
                    pattern: const StrokePattern.dotted(spacingFactor: 2),
                  ),
                ],
              );
            },
          ),
        MarkerLayer(
          markers: [
            if (guess != null)
              _marker(
                guess,
                AnimatedBuilder(
                  animation: _drop,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(0, _dropY.value),
                    child: Opacity(opacity: _dropFade.value, child: child),
                  ),
                  child: _pinFor(color: p.primary, icon: AppIcons.user, label: l.gameWhereGuessPin),
                ),
              ),
            if (answer != null)
              _marker(
                answer,
                ScaleTransition(
                  scale: _pop,
                  alignment: Alignment.bottomCenter,
                  child: _pinFor(color: p.success, icon: AppIcons.check, label: widget.answerLabel),
                ),
              ),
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
        // Yakınlaştırma: ince çerçeveli tek hap, iki düğme arasında ayırıcı çizgi.
        Positioned(
          right: 10,
          bottom: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.sf,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: p.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIconButton(
                  icon: AppIcons.plus,
                  semanticLabel: l.gameWhereZoomIn,
                  onPressed: () => _zoom(1),
                  color: p.ink,
                  size: zoomSize,
                  iconSize: zoomSize * .45,
                ),
                Container(width: zoomSize * .5, height: 1, color: p.line),
                AppIconButton(
                  icon: AppIcons.minus,
                  semanticLabel: l.gameWhereZoomOut,
                  onPressed: () => _zoom(-1),
                  color: p.ink,
                  size: zoomSize,
                  iconSize: zoomSize * .45,
                ),
              ],
            ),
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

  Marker _marker(LatLng point, Widget child) =>
      Marker(point: point, width: kPinBox, height: kPinBox, alignment: Alignment.topCenter, child: child);

  Widget _pinFor({required Color color, required String icon, required String label}) =>
      TeardropPin(color: color, icon: icon, label: label, selected: true, onTap: () {});
}
