import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/map/map_pin.dart';
import '../../../data/repositories/map_repository.dart';
import '../../../l10n/l10n.dart';
import '../../events/widgets/discover_palette.dart';
import '../../places/utils/directions.dart';
import '../location/location_provider.dart';
import '../utils/map_art.dart';
import '../view_model/map_view_model.dart';
import '../widgets/map_canvas.dart';
import '../widgets/map_icons.dart';
import '../widgets/map_preview_panel.dart';
import '../widgets/map_top_bar.dart';
import '../widgets/nearby_places_sheet.dart';
import '../widgets/nearest_strip.dart';

/// G3 · Harita (Keşfet sekmesi içinde). `?layer=events&cat=genclik-merkezi` ile açılabilir.
class MapView extends StatelessWidget {
  const MapView({super.key, this.initialLayer, this.initialCategory});

  final MapLayer? initialLayer;
  final String? initialCategory;

  static const _location = GeolocatorLocationProvider();

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        // İlk yükleme harita hazır olunca görünür alanla yapılır (onReady → updateBounds).
        create: (_) => MapViewModel(sl<MapRepository>(), _location, initialLayer: initialLayer, initialCategory: initialCategory),
        child: const _Body(),
      );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _map = MapController();
  Timer? _debounce;

  /// Kameranın iğnelere sığdırıldığı katman; kişi haritayı kendi yönetince (konumuma git, iğneye odaklan) yapılmaz.
  MapLayer? _fitted;
  bool _ready = false, _steered = false;

  MapViewModel get _vm => context.read<MapViewModel>();

  @override
  void dispose() {
    _debounce?.cancel();
    _map.dispose();
    super.dispose();
  }

  MapBounds _boundsOf(MapCamera c) {
    final b = c.visibleBounds;
    return MapBounds(south: b.south, west: b.west, north: b.north, east: b.east);
  }

  void _onCamera(MapCamera camera) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) _vm.updateBounds(_boundsOf(camera));
    });
  }

  Future<void> _locate() async {
    final l = context.l10n;
    final r = await _vm.locate();
    if (!mounted) return;
    if (r.isOk) {
      _steered = true;
      _map.move(r.position!, math.max(_map.camera.zoom, 14));
      return;
    }
    final settings = r.status == LocationStatus.deniedForever || r.status == LocationStatus.serviceDisabled;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(switch (r.status) {
          LocationStatus.serviceDisabled => l.mapLocationServiceOff,
          LocationStatus.denied || LocationStatus.deniedForever => l.mapLocationDenied,
          _ => l.mapLocationError,
        }),
        action: settings ? SnackBarAction(label: l.mapOpenSettings, onPressed: _vm.openLocationSettings) : null,
        // Eylemli snackbar süre dolunca kapanır, çarpıyla da kapatılır; ekran okuyucu, Kolay Mod ya da "Mesajlar
        // kendiliğinden kapanmasın" ayarında açık kalır (WCAG 2.2.1).
        persist: context.keepMessagesOpen,
        showCloseIcon: true,
        duration: const Duration(seconds: 6),
      ));
  }

  void _openDetail(MapPin pin) {
    final id = pin.targetId;
    if (id == null) return;
    context.push(switch (pin.layer) {
      MapLayer.places => Routes.place(id),
      MapLayer.events => Routes.event(id),
      MapLayer.opportunities => Routes.opportunity(id),
    });
  }

  void _focus(MapPin pin) {
    _steered = true;
    _vm.focusPin(pin);
    _map.move(LatLng(pin.lat, pin.lng), math.max(_map.camera.zoom, 15));
  }

  Color _colorOf(MapPin pin) {
    final p = context.palette;
    final fallback = switch (pin.layer) {
      MapLayer.places => p.primary,
      MapLayer.events => p.primary,
      MapLayer.opportunities => p.hotFill,
    };
    // Fırsat iğnesinin kendi rengi her fırsatta aynı (pembe): kategorinin rengi öne geçer, çipteki noktayla eşleşir.
    final color = pin.layer == MapLayer.opportunities
        ? _vm.categoryOf(pin)?.color ?? pin.color
        : pin.color ?? _vm.categoryOf(pin)?.color;
    return paletteColor(p, color, fallback: fallback);
  }

  String _artOf(MapPin pin) => MapArt.ofPin(pin, categoryLabel: _vm.categoryOf(pin)?.label);

  /// Açılışta ve katman değişince bir kez: kamera katmanın bütün iğnelerini gösterecek kadar uzaklaşır. Canlıda tesisler
  /// Gemlik'ten Orhaneli'ye yayılır; Bursa merkezindeki açılış görünümünde çoğu ekran dışında kalıyordu. Üst çubuk ve
  /// alttaki şerit/önizleme kadar kenar boşluğu bırakılır; yakın iğnelerde sokak ölçeğinden öteye yaklaşılmaz.
  void _fitPins(MapViewModel vm, EdgeInsets safe, double bottomInset) {
    if (!_ready || _steered || _fitted == vm.layer) return;
    final pins = vm.visiblePins;
    if (pins.isEmpty) return;
    _fitted = vm.layer;
    final points = [for (final p in pins) LatLng(p.lat, p.lng)];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _steered) return;
      _map.fitCamera(
        CameraFit.coordinates(coordinates: points, padding: EdgeInsets.fromLTRB(36, safe.top + 180, 36, bottomInset + 170), maxZoom: 14),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<MapViewModel>();
    final selected = vm.selectedPin;
    final padding = MediaQuery.paddingOf(context);
    final bottomInset = math.max(padding.bottom, AppSpacing.tabBarHeight);
    _fitPins(vm, padding, bottomInset);
    // Etkinlik ve fırsat katmanının liste karşılığı: haritayı kullanamayan da aynı içeriğe ulaşır (WCAG 1.3.1, 2.5.1).
    // Yerlerin listesi üstteki "Yakınımdaki yerler"de; boş katmanda bağlantıyı durum hapı gösterir.
    final listRoute = switch (vm.layer) {
      MapLayer.places => null,
      MapLayer.events => Routes.events,
      MapLayer.opportunities => Routes.opportunities,
    };
    final showList = listRoute != null && !_StatusPill.offersList(vm);
    return Scaffold(
      backgroundColor: p.mapLand,
      body: Stack(
        children: [
          Positioned.fill(
            // Harita bir bakışta özetlenir: kaç nokta gösterildiği (iğneler ayrıca tek tek okunur).
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: l.a11yEventsMapSummary(vm.visiblePins.length),
              child: MapCanvas(
                controller: _map,
                pins: vm.visiblePins,
                selectedId: selected?.id,
                userLocation: vm.userLocation,
                colorOf: _colorOf,
                artOf: _artOf,
                onPin: (pin) => vm.selectPin(pin.id),
                onBackgroundTap: () => vm.selectPin(null),
                onCameraChanged: _onCamera,
                onReady: () {
                  _ready = true;
                  vm.updateBounds(_boundsOf(_map.camera));
                },
              ),
            ),
          ),
          Positioned(
            top: padding.top + 8,
            left: 0,
            right: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MapTopBar(
                  layer: vm.layer,
                  categories: vm.categories,
                  categoryId: vm.categoryId,
                  onBack: () => context.canPop() ? context.pop() : context.go(Routes.home),
                  onNearby: () => NearbyPlacesSheet.show(context, knownLocation: vm.userLocation, location: MapView._location),
                  onLayer: vm.setLayer,
                  onCategory: vm.toggleCategory,
                  showCategories: vm.showCategories,
                ),
                _StatusPill(vm: vm),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (showList) ...[
                              _ListButton(label: l.mapLayerOpenList, onTap: () => context.go(listRoute)),
                              const SizedBox(height: 8),
                            ],
                            // Karoların üstünde yazı okunsun: düz zemin (WCAG 1.4.3).
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(6)),
                              child: Text(l.mapAttribution, style: AppTypography.body(10, weight: FontWeight.w700, color: p.mut)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      vm.locating
                          ? SizedBox.square(dimension: 48, child: Center(child: CircularProgressIndicator(strokeWidth: 3, color: p.teal)))
                          : AppIconButton(
                              icon: MapIcons.navigate,
                              semanticLabel: l.mapGoToMyLocation,
                              onPressed: _locate,
                              size: 48,
                              background: p.sf,
                              color: p.teal,
                              shadow: true,
                            ),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: context.reduceMotion ? Duration.zero : AppDurations.sheet,
                  transitionBuilder: (child, a) => SizeTransition(sizeFactor: a, axisAlignment: 1, child: child),
                  child: selected == null
                      ? NearestStrip(
                          key: const ValueKey('nearest'),
                          items: vm.nearestPlaces(),
                          categoryLabelOf: (pin) => vm.categoryOf(pin)?.label ?? '',
                          distanceOf: vm.distanceTo,
                          onTap: _focus,
                        )
                      : MapPreviewPanel(
                          key: ValueKey(selected.id),
                          pin: selected,
                          art: _artOf(selected),
                          onDetail: selected.targetId == null ? null : () => _openDetail(selected),
                          onDirections: () => openDirections(context, directionsUri(selected.lat, selected.lng), failureMessage: l.mapDirectionsFailed),
                          onClose: () => vm.selectPin(null),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Haritanın altında, etkinlik / fırsat katmanında aynı içeriğin listesine götüren düğme.
class _ListButton extends StatelessWidget {
  const _ListButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(24), boxShadow: p.cardShadow),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(AppIcons.grid, size: 18, color: p.teal, strokeWidth: 2.4),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: AppTypography.body(14, weight: FontWeight.w900, color: p.teal))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Üst çubuğun altındaki küçük durum bildirimi: yükleniyor / hata / boş katman.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.vm});

  final MapViewModel vm;

  /// Boş etkinlik / fırsat katmanında hap "Listeye git" bağlantısını kendisi gösterir.
  static bool offersList(MapViewModel vm) =>
      vm.state is ViewSuccess && vm.visiblePins.isEmpty && vm.categoryId == null && vm.layer != MapLayer.places;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final state = vm.state;
    final Widget? child = switch (state) {
      ViewError(:final error, :final cached) when cached == null => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(errorMessageOf(context, error), style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink))),
            TextButton(onPressed: vm.load, child: Text(l.commonRetry, style: AppTypography.body(13, weight: FontWeight.w900, color: p.teal))),
          ],
        ),
      ViewError() => const OfflineBanner(margin: EdgeInsets.zero),
      // Etkinlik ve fırsat katmanı bölgeden değil veriden boş kalır (etkinlik yok / fırsatlara şube konumu girilmemiş):
      // mesaj bunu söyler ve listeye götürür.
      ViewSuccess() when offersList(vm) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                vm.layer == MapLayer.events ? l.mapLayerEmptyEvents : l.mapLayerEmptyOpportunities,
                style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink),
              ),
            ),
            TextButton(
              onPressed: () => context.go(vm.layer == MapLayer.events ? Routes.events : Routes.opportunities),
              child: Text(l.mapLayerOpenList, style: AppTypography.body(13, weight: FontWeight.w900, color: p.teal)),
            ),
          ],
        ),
      ViewSuccess() when vm.visiblePins.isEmpty => Text(l.mapLayerEmpty, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink)),
      ViewLoading(:final previous) when previous == null => SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2.5, color: p.teal, semanticsLabel: l.commonLoading),
        ),
      _ => null,
    };
    if (child == null) return const SizedBox.shrink();
    return Center(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 2, 16, 0),
        padding: child is OfflineBanner ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(20), boxShadow: p.cardShadow),
        child: Semantics(liveRegion: true, child: child),
      ),
    );
  }
}
