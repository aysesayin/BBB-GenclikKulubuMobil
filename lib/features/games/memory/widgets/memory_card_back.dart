import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../widgets/frame/frame.dart';
import 'memory_style.dart';

/// Kapalı kartın arka yüzü: marka gradyanı (turkuaz → yeşil, koyu temada derin tonlar), üstünde ince çini kafesi ve
/// ortada beyaz madalyon içinde sekiz köşeli yıldız (Bursa çinilerindeki motif). Bütün kartlarda aynı.
class MemoryCardBackArt extends StatelessWidget {
  const MemoryCardBackArt({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GameSurface(
      radius: memoryCardRadius,
      borderColor: p.primary.withValues(alpha: .55),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: p.heroGradient),
        child: CustomPaint(
          painter: _BackPainter(
            lattice: p.paper.withValues(alpha: .16),
            medal: p.paper,
            star: p.heroStart,
            ring: p.heroEnd,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _BackPainter extends CustomPainter {
  const _BackPainter({required this.lattice, required this.medal, required this.star, required this.ring});

  final Color lattice, medal, star, ring;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = lattice
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    // Çini kafesi: iki yönlü çapraz çizgiler, baklava dilimleri.
    final gap = math.max(12.0, size.shortestSide / 4);
    final span = size.width + size.height;
    for (var d = -size.height; d < span; d += gap) {
      canvas
        ..drawLine(Offset(d, 0), Offset(d + size.height, size.height), line)
        ..drawLine(Offset(d + size.height, 0), Offset(d, size.height), line);
    }
    // Madalyon: beyaz daire, renkli ince halka, içinde sekiz köşeli yıldız.
    final c = size.center(Offset.zero);
    final r = size.shortestSide * .24;
    canvas
      ..drawCircle(c, r + 2, Paint()..color = lattice)
      ..drawCircle(c, r, Paint()..color = medal)
      ..drawCircle(
        c,
        r * .82,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    final k = r * .52;
    final starPaint = Paint()..color = star;
    for (final turn in const [0.0, math.pi / 4]) {
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate(turn)
        ..drawRect(Rect.fromCenter(center: Offset.zero, width: k * 1.42, height: k * 1.42), starPaint)
        ..restore();
    }
    canvas.drawCircle(c, k * .3, Paint()..color = medal);
  }

  @override
  bool shouldRepaint(_BackPainter old) =>
      old.lattice != lattice || old.medal != medal || old.star != star || old.ring != ring;
}
