import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../data/strip_art.dart';
import '../strip_colors.dart';

/// Şeridin bir yanındaki süs. Hiçbir süs aynalanmaz ve döndürülmez: sağ yanda yalnız kümenin yerleri farklıdır. Metin
/// yönüne bakılmaz, sağdan sola dilde de aynı çizilir.
class StripSidePainter extends CustomPainter {
  const StripSidePainter({required this.ornament, required this.colors, required this.right, required this.compact});

  final String ornament;
  final StripColors colors;
  final bool right;

  /// Dar şerit: ay yıldız küçük boyda.
  final bool compact;

  /// Dar şeritte ay yıldızın yüksekliği (genişlik oranla gelir).
  static const compactEmblemHeight = 36.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final art = StripArt.instance;
    switch (ornament) {
      case 'ay-yildiz':
        final box = art.emblemBox;
        final scale = compact ? compactEmblemHeight / box.height : 1.0;
        canvas
          ..translate(size.width / 2, size.height / 2)
          ..scale(scale)
          ..translate(-box.center.dx, -box.center.dy)
          ..drawPath(art.emblem, Paint()..color = colors.body);
      case 'abide':
        final scale = art.monumentHeight / art.monumentSize.height;
        canvas
          ..translate((size.width - art.monumentSize.width * scale) / 2, size.height - art.monumentHeight)
          ..scale(scale);
        _parts(canvas, art.monument);
      case 'yarim-bayrak':
        if (right) return;
        canvas.translate((size.width - StripArt.flagSize.width) / 2, size.height - StripArt.flagSize.height);
        _parts(canvas, art.flag);
      default:
        // Küme küçültülmez: sol sola, sağ sağa yaslı; sığmayan iç motifler kırpılır.
        final box = art.clusterSize;
        canvas.translate(right ? size.width - box.width : 0, (size.height - box.height) / 2);
        for (final spot in right ? art.clusterRight : art.clusterLeft) {
          _motif(canvas, art.motif(ornament), spot);
        }
    }
  }

  void _parts(Canvas canvas, List<(Path, Color)> parts) {
    for (final (path, color) in parts) {
      canvas.drawPath(path, Paint()..color = color);
    }
  }

  void _motif(Canvas canvas, List<StripShape> shapes, StripSpot spot) {
    canvas
      ..save()
      ..translate(spot.center.dx, spot.center.dy)
      ..scale(spot.scale);
    for (final s in shapes) {
      final paint = Paint()..color = s.detail != spot.swap ? colors.detail : colors.body;
      final stroke = s.stroke;
      if (stroke != null) {
        for (final dot in s.shape.dots) {
          canvas.drawCircle(dot, stroke / 2, paint);
        }
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      canvas.drawPath(s.shape.path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StripSidePainter old) =>
      old.ornament != ornament || old.colors != colors || old.right != right || old.compact != compact;
}

/// Mahya: ipler, minareler, ışıklar. Oranı bozulmadan sığdırılır, yatayda ortalı, alta yaslı; yanıp sönme yok.
class MahyaPainter extends CustomPainter {
  const MahyaPainter({required this.mahya, required this.colors, required this.wide});

  final StripMahya mahya;
  final StripColors colors;
  final bool wide;

  static const _white = ui.Color(0xFFFFFFFF), _black = ui.Color(0xFF000000), _glow = ui.Color(0xFFF5C542);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / mahya.width, 1.0);
    canvas
      ..clipRect(Offset.zero & size)
      ..translate((size.width - mahya.width * scale) / 2, size.height - 72 * scale)
      ..scale(scale);
    Paint line(ui.Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(mahya.ropes, line(_white.withValues(alpha: .4)))
      ..drawPath(
        mahya.minarets,
        Paint()..color = wide ? colors.detail.withValues(alpha: .45) : _black.withValues(alpha: .33),
      )
      ..drawPath(mahya.minarets, line(colors.detail));
    Paint dots(ui.Color color) => Paint()
      ..color = color
      ..strokeWidth = mahya.lightSize
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawRawPoints(ui.PointMode.points, mahya.lights, dots(_glow)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2))
      ..drawRawPoints(ui.PointMode.points, mahya.lights, dots(colors.body));
  }

  @override
  bool shouldRepaint(MahyaPainter old) => old.mahya != mahya || old.colors != colors || old.wide != wide;
}
