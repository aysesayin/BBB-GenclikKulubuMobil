import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Pin işaretçisinin kutusu: en büyük (seçili) iğne ve gölgesi sığar.
const double kPinBox = 76;

/// Harita iğnesi: beyaz daire içinde kategorinin renkli çizimi ([CategoryArt]), kategori renginde halka ve aşağı
/// bakan uç. Seçili iğne büyür (42 → 54 px). Uç kutunun alt ortasına denk gelir → `Marker(alignment: Alignment.topCenter)`.
/// Çizim yerine çizgi ikon da alabilir ("Nerede?" oyununun tahmin/cevap iğnesi): ikon halka renginde çizilir.
class TeardropPin extends StatelessWidget {
  const TeardropPin({super.key, required this.color, this.art, this.icon, required this.label, required this.selected, required this.onTap})
    : assert((art == null) != (icon == null), 'art ya da icon');

  /// Halka ve uç rengi (kategorinin rengi).
  final Color color;

  /// [CategoryArt] anahtarı.
  final String? art;

  /// [art] yerine çizgi ikon yolu.
  final String? icon;
  final String label;
  final bool selected;

  /// null → yalnız gösterim (dokunulmaz, düğme değil).
  final VoidCallback? onTap;

  static const _size = 54.0, _ring = 4.0, _tip = 14.0, _smallScale = 42 / 54;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pin = ExcludeSemantics(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedScale(
          scale: selected ? 1 : _smallScale,
          alignment: Alignment.bottomCenter,
          duration: context.reduceMotion ? Duration.zero : AppDurations.fast,
          curve: Curves.easeOutBack,
          child: SizedBox(
            width: _size,
            height: _size + _tip * math.sqrt1_2 - 2,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: _size - _tip / 2 - 2,
                  child: Transform.rotate(
                    angle: math.pi / 4,
                    child: Container(width: _tip, height: _tip, color: color),
                  ),
                ),
                Container(
                  width: _size,
                  height: _size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: _ring),
                    boxShadow: [BoxShadow(color: p.shadowColor, blurRadius: 14, offset: const Offset(0, 6))],
                  ),
                  child: switch (art) {
                    final art? => CategoryArt(art, size: 32),
                    _ => AppIcon(icon!, size: 26, color: color, strokeWidth: 2.6),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final tap = onTap;
    if (tap == null) return Semantics(label: label, selected: selected, child: pin);
    // Klavyeyle de odaklanır ve Enter / Boşluk ile seçilir (WCAG 2.1.1); seçili durum düğmenin kendisinde.
    return Pressable(
      onTap: tap,
      haptic: PressHaptic.selection,
      scale: PressScale.none,
      overlay: false,
      circle: true,
      selected: selected,
      semanticLabel: label,
      child: pin,
    );
  }
}

/// Küme balonu: 50 px daire, koyu dolgu, "+N".
class ClusterBubble extends StatelessWidget {
  const ClusterBubble({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      scale: PressScale.small,
      circle: true,
      overlayColor: p.paper,
      semanticLabel: l.mapClusterSemantics(count),
      child: ExcludeSemantics(
        child: Container(
          width: 50,
          height: 50,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: p.onTile,
            shape: BoxShape.circle,
            border: Border.all(color: p.paper, width: 3),
            boxShadow: [BoxShadow(color: p.shadowColor, blurRadius: 14, offset: const Offset(0, 6))],
          ),
          // Büyük yazıda "+11" balona sığacak kadar küçülür, kesilmez (WCAG 1.4.4).
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(l.mapClusterLabel(count), maxLines: 1, style: AppTypography.body(14, weight: FontWeight.w900, color: p.paper)),
          ),
        ),
      ),
    );
  }
}

/// Kullanıcı konumu: 22 px dolgu + 4 px beyaz çerçeve + 10 px yumuşak halka.
class UserLocationDot extends StatelessWidget {
  const UserLocationDot({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: context.l10n.mapMyLocation,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: p.primary,
          shape: BoxShape.circle,
          border: Border.all(color: p.paper, width: 4),
          boxShadow: [BoxShadow(color: p.tealS, spreadRadius: 10)],
        ),
      ),
    );
  }
}
