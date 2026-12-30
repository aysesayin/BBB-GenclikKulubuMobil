import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/l10n.dart';
import '../../../events/widgets/sport_photos.dart';

/// Tenis sayfasının giriş kartı: başlangıçta düz renk üstünde başlık ve kısa açıklama, sonda tenis fotoğrafı; arada
/// eğik beyaz kort çizgisi. Yazı fotoğrafın üstüne binmez, karartma gerekmez. Büyük yazıda (Kolay Mod dahil) fotoğraf
/// üste geçer, yazı kartın tam genişliğini kullanır.
class TennisHero extends StatelessWidget {
  const TennisHero({super.key});

  static const minHeight = 196.0;

  /// Yan yana düzende fotoğrafın payı ve kort çizgisinin eğimi / kalınlığı.
  static const _photoShare = 0.5, _slant = 52.0, _stripe = 6.0;

  /// Bu yazı ölçeğinden sonra başlık yarım karta sığmaz, fotoğraf üste geçer.
  static const _stackedFrom = 1.15;

  /// Fotoğrafın gösterilen bölgesi: yan yana düzende top ve direk, üstteyken top ve file.
  static const _ball = Rect.fromLTWH(190, 360, 384, 430), _wide = Rect.fromLTWH(100, 330, 980, 398);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Açık temada marka renginin koyu tonunda beyaz yazı, koyu temada yumuşak zeminde açık yazı: ikisi de ≥ 4,5:1.
    final (fill, ink) = p.isDark ? (p.tealS, p.ink) : (p.teal, Colors.white);
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 10 * _stackedFrom;
    final texts = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.tenisHeroTitle, style: AppTypography.display(28, color: ink, height: 1.08)),
        const SizedBox(height: 8),
        Text(l.tenisHeroBody, style: AppTypography.body(14, color: ink, height: 1.35)),
      ],
    );
    return Semantics(
      container: true,
      label: '${l.tenisHeroTitle}. ${l.tenisHeroBody}',
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: ColoredBox(color: fill, child: stacked ? _stacked(texts) : _sideBySide(context, texts)),
        ),
      ),
    );
  }

  Widget _stacked(Widget texts) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 130, child: _FocusedPhoto(focus: _wide)),
          const SizedBox(height: _stripe, child: ColoredBox(color: Colors.white)),
          Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 18), child: texts),
        ],
      );

  Widget _sideBySide(BuildContext context, Widget texts) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, c) {
        final photoWidth = c.maxWidth * _photoShare;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minHeight),
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                width: photoWidth + _stripe,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipPath(
                      clipper: _CourtLineClipper(inset: 0, slant: _slant, rtl: rtl),
                      child: const ColoredBox(color: Colors.white),
                    ),
                    ClipPath(
                      clipper: _CourtLineClipper(inset: _stripe, slant: _slant, rtl: rtl),
                      child: const _FocusedPhoto(focus: _ball),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(18, 16, photoWidth + _stripe, 16),
                child: texts,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Tenis fotoğrafının [focus] bölgesini (kaynak pikseliyle) kutunun ortasına alır: bölge kutuya sığar ya da kutuyu
/// aşan kenarı kırpılır, fotoğraf kutuyu hep doldurur.
class _FocusedPhoto extends StatelessWidget {
  const _FocusedPhoto({required this.focus});

  final Rect focus;

  /// `tenis.webp` ölçüsü.
  static const _source = Size(1080, 810);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          final box = c.biggest;
          final scale = [box.width / focus.width, box.height / focus.height].reduce(math.max);
          final width = _source.width * scale, height = _source.height * scale;
          return ClipRect(
            child: Stack(
              children: [
                Positioned(
                  left: (box.width / 2 - focus.center.dx * scale).clamp(math.min(0.0, box.width - width), 0.0),
                  top: (box.height / 2 - focus.center.dy * scale).clamp(math.min(0.0, box.height - height), 0.0),
                  width: width,
                  height: height,
                  child: Image.asset(
                    SportPhotos.tennisHero,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

/// Yazı tarafındaki kenarı eğik kesim: üstte [slant] kadar içeriden başlar, altta [inset]'e iner. Sağdan sola dilde
/// fotoğraf solda olduğundan kesim aynalanır.
class _CourtLineClipper extends CustomClipper<Path> {
  const _CourtLineClipper({required this.inset, required this.slant, required this.rtl});

  final double inset, slant;
  final bool rtl;

  @override
  Path getClip(Size size) {
    double x(double fromInner) => rtl ? size.width - fromInner : fromInner;
    return Path()
      ..moveTo(x(inset + slant), 0)
      ..lineTo(x(size.width), 0)
      ..lineTo(x(size.width), size.height)
      ..lineTo(x(inset), size.height)
      ..close();
  }

  @override
  bool shouldReclip(_CourtLineClipper old) => old.inset != inset || old.slant != slant || old.rtl != rtl;
}
