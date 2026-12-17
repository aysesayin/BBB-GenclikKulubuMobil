import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';

/// Haritanın sağ altındaki yakınlaştırma hapı: ince çerçeveli, yumuşak gölgeli; iki düğme arasında ayırıcı çizgi.
/// Kolay Mod'da düğmeler 56 px.
class WhereZoomControl extends StatelessWidget {
  const WhereZoomControl({super.key, required this.onZoomIn, required this.onZoomOut});

  final VoidCallback onZoomIn, onZoomOut;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final size = context.easyMode ? 56.0 : 44.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: p.line),
        boxShadow: GameSurface.softShadow(p),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIconButton(
            icon: AppIcons.plus,
            semanticLabel: l.gameWhereZoomIn,
            onPressed: onZoomIn,
            color: p.ink,
            size: size,
            iconSize: size * .45,
          ),
          Container(width: size * .5, height: 1, color: p.line),
          AppIconButton(
            icon: AppIcons.minus,
            semanticLabel: l.gameWhereZoomOut,
            onPressed: onZoomOut,
            color: p.ink,
            size: size,
            iconSize: size * .45,
          ),
        ],
      ),
    );
  }
}

/// Harita verisinin kaynağı (sol alt, küçük ve dokunulmaz).
class WhereMapAttribution extends StatelessWidget {
  const WhereMapAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: p.sf.withValues(alpha: .85), borderRadius: BorderRadius.circular(6)),
        child: Text(
          context.l10n.mapAttribution,
          style: AppTypography.body(10, weight: FontWeight.w600, color: p.mut),
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }
}

/// Cevaptan sonra tahmin ile doğru konum arasındaki çizginin ortasında uzaklık etiketi ("1,7 km"). İki iğne ekranda
/// üst üste binecek kadar yakınsa çizilmez (iğneleri örtmesin). Aynı bilgi tur kartında yazdığı için ekran okuyucu atlar.
/// [progress] 0→1: etiket büyüyerek belirir (doğru konum iğnesiyle aynı anda).
class WhereDistanceTag extends StatelessWidget {
  const WhereDistanceTag({super.key, required this.from, required this.to, required this.text, required this.progress});

  final LatLng from, to;
  final String text;
  final Animation<double> progress;

  /// İki iğne arasında bundan az piksel varsa etiket yok.
  static const minGap = 96.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cam = MapCamera.of(context);
    final gap = (cam.latLngToScreenOffset(from) - cam.latLngToScreenOffset(to)).distance;
    if (gap < minGap) return const SizedBox.shrink();
    final mid = LatLng((from.latitude + to.latitude) / 2, (from.longitude + to.longitude) / 2);
    return ExcludeSemantics(
      child: MarkerLayer(
        markers: [
          Marker(
            point: mid,
            width: 160,
            height: 44,
            child: IgnorePointer(
              child: Center(
                child: ScaleTransition(
                  scale: progress,
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: p.ink,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        boxShadow: GameSurface.softShadow(p),
                      ),
                      child: Text(text, maxLines: 1, style: AppTypography.number(13, color: p.bg)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
