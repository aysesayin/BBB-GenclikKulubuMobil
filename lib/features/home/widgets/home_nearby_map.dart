import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_feed.dart';
import '../../../l10n/l10n.dart';
import '../../places/utils/directions.dart';

/// "Yakınındaki Yerler" mini haritası (tasarım A1d): yollu harita çizimi, kişinin konumu ve yön konisi, en çok üç
/// yer için kategorisi yazılı hap. En yakın yer büyük ve turkuaz, köşesinde mesafesi; konum yokken hepsi aynı boyda.
/// Haplar tasarımdaki sabit yerlerde durur (gerçek yön değil); çizim 353×168 tasarımından ölçeklenir.
class HomeNearbyMap extends StatelessWidget {
  const HomeNearbyMap({super.key, required this.nearby});

  final HomeNearby nearby;

  static const height = 168.0;
  static const _designWidth = 353.0;

  /// Hapların tasarımdaki yeri: (orta x, üst y). İlki en yakın yer.
  static const _slots = [(214.0, 20.0), (96.0, 88.0), (296.0, 110.0)];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final located = nearby.located;
    return SizedBox(
      height: height,
      child: ColoredBox(
        color: p.mapLand,
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            // Çizim BoxFit.cover ile ortalanır; haplar aynı dönüşümle yerleşir.
            final s = math.max(w / _designWidth, 1.0);
            Offset at(double x, double y) => Offset((x - _designWidth / 2) * s + w / 2, (y - height / 2) * s + height / 2);
            final count = nearby.located ? nearby.moreCount : nearby.total;
            return Stack(
              children: [
                Positioned.fill(child: SvgArt(_art(p, located: located), width: w, height: height, fit: BoxFit.cover)),
                for (final (i, place) in nearby.places.take(_slots.length).indexed)
                  Positioned.fill(
                    child: CustomSingleChildLayout(
                      delegate: _CenterTop(at(_slots[i].$1, i == 0 && !located ? _slots[i].$2 + 6 : _slots[i].$2)),
                      child: _PlacePill(place: place, big: i == 0 && located),
                    ),
                  ),
                if (count > 0)
                  PositionedDirectional(
                    start: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: p.buanFill, borderRadius: BorderRadius.circular(14)),
                      child: Text(
                        located ? l.homeNearbyMore(count) : l.homeNearbyTotal(count),
                        style: AppTypography.body(12, weight: FontWeight.w900, color: p.onBuan),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Harita: nehir, iki park, yollar; konum biliniyorsa kişinin noktası, yön konisi ve en yakına noktalı yol.
  static String _art(AppPalette p, {required bool located}) {
    final road = p.mapRoad.hex;
    final me = located
        ? '<path d="M176 92 L160 62 A34 34 0 0 1 192 62 Z" fill="${p.tealB.hex}" fill-opacity=".22"/>'
              '<g fill="${p.teal.hex}"><circle cx="185" cy="85" r="1.8"/><circle cx="194" cy="79" r="1.8"/>'
              '<circle cx="202" cy="73" r="1.8"/><circle cx="209" cy="67" r="1.8"/></g>'
              '<circle cx="176" cy="92" r="7.5" fill="${p.tealB.hex}" stroke="#FFFFFF" stroke-width="3"/>'
        : '';
    return '<svg viewBox="0 0 353 168">'
        '<path d="M-10 142 C60 122 110 152 170 132 S280 94 370 104" stroke="${p.mapWater.hex}" stroke-width="16" fill="none"/>'
        '<path d="M250 0c30 10 60 0 103 8v46c-40 6-80-6-103-20z" fill="${p.mapPark.hex}"/>'
        '<path d="M18 14c30-6 60 4 62 24s-30 30-58 24-30-42-4-48z" fill="${p.mapPark.hex}"/>'
        '<path d="M-10 70 L370 92" stroke="$road" stroke-width="9"/><path d="M130 -10 L200 180" stroke="$road" stroke-width="7"/>'
        '<path d="M300 -10 L250 180" stroke="$road" stroke-width="5"/>'
        '<path d="M-10 30 C80 40 160 20 360 50" stroke="$road" stroke-width="4" fill="none"/>'
        '<path d="M40 180 L90 -10" stroke="$road" stroke-width="4"/>$me</svg>';
  }
}

/// Çocuğu [anchor] x'ine ortalar, üstünü [anchor] y'sine koyar; kenardan 8 px içeride tutar.
class _CenterTop extends SingleChildLayoutDelegate {
  const _CenterTop(this.anchor);

  final Offset anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      Offset((anchor.dx - childSize.width / 2).clamp(8.0, math.max(8.0, size.width - 8 - childSize.width)), anchor.dy);

  @override
  bool shouldRelayout(_CenterTop oldDelegate) => oldDelegate.anchor != anchor;
}

/// Kategorisi yazılı hap: beyaz dairede renkli çizim, kategori adı, altta yere inen uç. [big]: en yakın yer
/// (turkuaz, büyük, köşede mesafe).
class _PlacePill extends StatelessWidget {
  const _PlacePill({required this.place, required this.big});

  final HomeNearbyPlace place;
  final bool big;

  static const _darkText = Color(0xFF14121F);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = big ? p.teal : p.grnT;
    final fg = ThemeData.estimateBrightnessForColor(bg) == Brightness.dark ? Colors.white : _darkText;
    final h = big ? 36.0 : 30.0;
    final tip = big ? 12.0 : 10.0;
    final m = place.distanceMeters;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: -tip / 2 - 1,
          child: Center(
            child: Transform.rotate(angle: math.pi / 4, child: SizedBox.square(dimension: tip, child: ColoredBox(color: bg))),
          ),
        ),
        // Büyük yazıda hap uzar, kategori adı kırpılmaz (WCAG 1.4.4).
        Container(
          constraints: BoxConstraints(minHeight: h),
          padding: EdgeInsetsDirectional.fromSTEB(3, 3, big ? 12 : 10, 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(h / 2),
            boxShadow: const [BoxShadow(color: Color(0x40140F28), blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: h - 6,
                height: h - 6,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: HomeNearbyIcon(place.kind, size: big ? 25 : 20),
              ),
              SizedBox(width: big ? 6 : 5),
              Text(nearbyKindLabel(context.l10n, place.kind), style: AppTypography.body(big ? 13 : 12, weight: FontWeight.w900, color: fg)),
            ],
          ),
        ),
        if (big && m != null)
          Positioned(
            right: -12,
            top: -11,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: _darkText,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Text(formatDistance(context, m), style: AppTypography.body(11, weight: FontWeight.w900, color: Colors.white)),
            ),
          ),
      ],
    );
  }
}

/// Yer türünün adı (haptaki ve ekran okuyucudaki).
String nearbyKindLabel(AppLocalizations l, String kind) => switch (kind) {
  'building' => l.homeNearbyKindBuilding,
  'complex' => l.homeNearbyKindComplex,
  'target' => l.homeNearbyKindTarget,
  'pool' => l.homeNearbyKindPool,
  'tennis' => l.homeNearbyKindTennis,
  'camp' => l.homeNearbyKindCamp,
  'ball' => l.homeNearbyKindBall,
  _ => l.homeNearbyKindPlace,
};

/// Yer türünün renkli çizimi (beyaz daire üstünde durur; renkler açık ve koyu temada aynı): building → yıldız
/// tabelalı gençlik merkezi · complex → önünde top olan gençlik ve spor merkezi · target → okçuluk hedefi ·
/// pool → can simidi · tennis → tenis topu · camp → çadır · ball → futbol topu. Çizimler haritayla ortak ([CategoryArt]).
class HomeNearbyIcon extends StatelessWidget {
  const HomeNearbyIcon(this.kind, {super.key, this.size = 20});

  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) => CategoryArt(kind, size: size);
}
