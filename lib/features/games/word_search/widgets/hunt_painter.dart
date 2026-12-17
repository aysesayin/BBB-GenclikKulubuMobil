import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/hunt_puzzle.dart';
import 'hunt_style.dart';

/// Izgaradaki bir kapsül: [from] hücresinin ortasından [to] hücresinin ortasına (aynı hücre → daire).
@immutable
class HuntStroke {
  const HuntStroke({
    required this.from,
    required this.to,
    required this.fill,
    required this.edge,
    this.edgeWidth = 1.5,
    this.grow = 1,
  });

  final HuntCell from, to;
  final Color fill, edge;
  final double edgeWidth;

  /// Kapsülün çizilen payı (0–1): bulunan kelime baştan sona uzayarak gelir.
  final double grow;

  @override
  bool operator ==(Object other) =>
      other is HuntStroke &&
      other.from == from &&
      other.to == to &&
      other.fill == fill &&
      other.edge == edge &&
      other.edgeWidth == edgeWidth &&
      other.grow == grow;

  @override
  int get hashCode => Object.hash(from, to, fill, edge, edgeWidth, grow);
}

/// Harflerin altındaki kapsüller: bulunan kelimeler, süren seçim, ipucu halkası. Kapsül kalınlığı hücrenin ~%78'i;
/// uçları yarım daire. İpucu halkası [hintPulse] ile hafifçe büyüyüp küçülür (hareket azaltılmışsa sabit).
class HuntPainter extends CustomPainter {
  HuntPainter({required this.cell, required this.strokes, this.hint, this.hintColor, this.hintPulse = 0});

  final double cell;
  final List<HuntStroke> strokes;
  final HuntCell? hint;
  final ({Color fill, Color edge})? hintColor;
  final double hintPulse;

  static const thickness = .78;

  Offset _center(HuntCell c) => Offset((c.col + .5) * cell, (c.row + .5) * cell);

  @override
  void paint(Canvas canvas, Size size) {
    final t = cell * thickness;
    for (final s in strokes) {
      final a = _center(s.from);
      final full = _center(s.to);
      final b = Offset.lerp(a, full, s.grow.clamp(0.0, 1.0))!;
      final d = b - a;
      canvas
        ..save()
        ..translate(a.dx, a.dy)
        ..rotate(math.atan2(d.dy, d.dx));
      final rect = RRect.fromRectAndRadius(Rect.fromLTWH(-t / 2, -t / 2, d.distance + t, t), Radius.circular(t / 2));
      canvas
        ..drawRRect(rect, Paint()..color = s.fill)
        ..drawRRect(
          rect.deflate(s.edgeWidth / 2),
          Paint()
            ..color = s.edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = s.edgeWidth,
        )
        ..restore();
    }
    final h = hint;
    final hc = hintColor;
    if (h != null && hc != null) {
      final r = t / 2 * (1 + .12 * hintPulse);
      canvas
        ..drawCircle(_center(h), r, Paint()..color = hc.fill)
        ..drawCircle(
          _center(h),
          r - 1.5,
          Paint()
            ..color = hc.edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
    }
  }

  @override
  bool shouldRepaint(HuntPainter old) =>
      old.cell != cell ||
      old.hint != hint ||
      old.hintPulse != hintPulse ||
      old.hintColor != hintColor ||
      !_same(old.strokes, strokes);

  static bool _same(List<HuntStroke> a, List<HuntStroke> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Bulunan kelimenin kapsülü (rengi listedeki sırasından).
HuntStroke huntFoundStroke(HuntPlacement p, HuntColor c, {double grow = 1}) =>
    HuntStroke(from: p.start, to: p.end, fill: c.fill, edge: c.edge, grow: grow);
