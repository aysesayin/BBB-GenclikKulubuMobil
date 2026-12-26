import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/utils/haptics.dart';
import '../../../../../data/models/buan_tasks/daily_spin.dart';

/// Şans çarkı. [targetIndex] null'dan bir değere geçince 3,2 sn easeOutQuart ile
/// (ya da baştan doluysa ilk karede) o dilime döner, her dilim geçişinde selectionClick haptik verir, sonunda [onEnd].
/// "Hareketi azalt" açıkken doğrudan sonuca atlar.
class SpinWheel extends StatefulWidget {
  const SpinWheel({
    super.key,
    required this.slices,
    required this.targetIndex,
    required this.onEnd,
    required this.semanticLabel,
    this.dimmed = false,
  });

  final List<SpinSlice> slices;
  final int? targetIndex;
  final VoidCallback onEnd;
  final String semanticLabel;
  final bool dimmed;

  @override
  State<SpinWheel> createState() => _SpinWheelState();
}

class _SpinWheelState extends State<SpinWheel> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: AppDurations.spin);
  Animation<double> _rotation = const AlwaysStoppedAnimation(0);
  double _deg = 0;
  int _lastSlice = 0;

  double get _sweep => 360 / math.max(1, widget.slices.length);

  @override
  void initState() {
    super.initState();
    _c.addListener(_tick);
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onEnd();
    });
    // Sallama modunda çark sonuçla birlikte yeni kurulur: hedef baştan doluysa ilk karede dön.
    final t = widget.targetIndex;
    if (t != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _spinTo(t);
      });
    }
  }

  @override
  void didUpdateWidget(SpinWheel old) {
    super.didUpdateWidget(old);
    final t = widget.targetIndex;
    if (t != null && old.targetIndex == null) _spinTo(t);
  }

  void _spinTo(int index) {
    final center = index * _sweep + _sweep / 2;
    final base = _deg - (_deg % 360);
    final target = base + 360 * 5 + (360 - center);
    if (context.reduceMotion) {
      setState(() => _deg = target);
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        if (mounted) widget.onEnd();
      });
      return;
    }
    _rotation = _c.drive(Tween<double>(begin: _deg, end: target).chain(CurveTween(curve: Curves.easeOutQuart)));
    _c.forward(from: 0);
  }

  void _tick() {
    _deg = _rotation.value;
    final under = (((360 - (_deg % 360)) % 360) / _sweep).floor();
    if (under != _lastSlice) {
      _lastSlice = under;
      Haptics.selection();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, box) {
        final size = math.max(120.0, math.min(320.0, math.min(box.maxWidth, box.maxHeight - 24)));
        final wheel = RepaintBoundary(
          child: CustomPaint(size: Size.square(size), painter: _WheelPainter(widget.slices, p)),
        );
        final pointer = size * .15;
        return Center(
          child: Semantics(
            label: widget.semanticLabel,
            image: true,
            child: AnimatedOpacity(
              duration: AppDurations.fast,
              opacity: widget.dimmed ? .5 : 1,
              child: SizedBox(
                width: size,
                height: size + pointer * .5,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Çarkın arkasındaki yumuşak mor ışık.
                    Positioned(
                      top: pointer * .5 + size * .08,
                      left: size * .08,
                      child: IgnorePointer(
                        child: Container(
                          width: size * .84,
                          height: size * .84,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: p.buanFill.withValues(alpha: .55), blurRadius: size * .22, spreadRadius: size * .04)],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: pointer * .5,
                      left: 0,
                      child: AnimatedBuilder(
                        animation: _c,
                        child: wheel,
                        builder: (_, child) => Transform.rotate(angle: _deg * math.pi / 180, child: child),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: size / 2 - pointer / 2,
                      child: CustomPaint(size: Size(pointer, pointer * 1.25), painter: _PointerPainter(p)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Çark çizimi (tasarım ölçüsü 300): koyu metalik çerçeve + ampuller, mor/beyaz dilimler, en büyük ödül altın,
/// ortada BUAN jetonlu göbek.
class _WheelPainter extends CustomPainter {
  _WheelPainter(this.slices, this.p);

  final List<SpinSlice> slices;
  final AppPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 300;
    final c = size.center(Offset.zero);
    final outer = 150 * k;
    final inner = 128 * k;
    final rim = Color.lerp(p.night, p.paper, .16)!;

    // Gölge + çerçeve.
    canvas.drawCircle(
      c.translate(0, 6 * k),
      outer - 2 * k,
      Paint()
        ..color = Colors.black.withValues(alpha: .45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * k),
    );
    canvas.drawCircle(
      c,
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [rim, p.night],
        ).createShader(Rect.fromCircle(center: c, radius: outer)),
    );
    canvas.drawCircle(
      c,
      outer - 1 * k,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * k
        ..color = p.cta.withValues(alpha: .85),
    );

    final n = slices.length;
    if (n == 0) return;
    final sweep = 2 * math.pi / n;
    final top = slices.map((s) => s.amount).reduce(math.max);
    final rect = Rect.fromCircle(center: c, radius: inner);

    for (var i = 0; i < n; i++) {
      final start = -math.pi / 2 + i * sweep;
      final jackpot = slices[i].amount == top && top > 0;
      final (Color fill, Color ink) = jackpot
          ? (p.cta, p.onTile)
          : i.isEven
          ? (p.paper, p.buanFill)
          : (p.buanFill, p.paper);
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..arcTo(rect, start, sweep, false)
        ..close();
      canvas.drawPath(path, Paint()..color = fill);

      final amount = TextPainter(
        text: TextSpan(
          text: Fmt.number(slices[i].amount),
          style: AppTypography.number(22 * k, color: ink),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final unit = TextPainter(
        text: TextSpan(
          text: 'BUAN',
          style: AppTypography.body(8.5 * k, weight: FontWeight.w900, color: ink.withValues(alpha: .7)).copyWith(letterSpacing: 1.2 * k),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate(start + sweep / 2 + math.pi / 2)
        ..translate(0, -86 * k);
      amount.paint(canvas, Offset(-amount.width / 2, -amount.height / 2 - 6 * k));
      unit.paint(canvas, Offset(-unit.width / 2, amount.height / 2 - 6 * k));
      canvas.restore();
      amount.dispose();
      unit.dispose();
    }

    // Dilim ayraçları: ince, yarı saydam çizgi.
    final divider = Paint()
      ..strokeWidth = 1.4 * k
      ..color = p.night.withValues(alpha: .18);
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * sweep;
      canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * inner, divider);
    }

    // Derinlik: kenara doğru hafif koyulaşma.
    canvas.drawCircle(
      c,
      inner,
      Paint()..shader = RadialGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: .16)], stops: const [.62, 1]).createShader(rect),
    );
    canvas.drawCircle(
      c,
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * k
        ..color = p.cta.withValues(alpha: .7),
    );

    // Çerçevedeki ampuller: dilim başına iki, beyaz / altın sırayla.
    final bulbs = n * 2;
    final bulbR = (outer + inner) / 2;
    for (var i = 0; i < bulbs; i++) {
      final a = -math.pi / 2 + i * (2 * math.pi / bulbs);
      final o = c + Offset(math.cos(a), math.sin(a)) * bulbR;
      final color = i.isEven ? p.paper : p.cta;
      canvas
        ..drawCircle(
          o,
          5.5 * k,
          Paint()
            ..color = color.withValues(alpha: .45)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * k),
        )
        ..drawCircle(o, 3.4 * k, Paint()..color = color);
    }

    // Göbek: beyaz halka + BUAN jetonu.
    canvas
      ..drawCircle(
        c.translate(0, 2 * k),
        32 * k,
        Paint()
          ..color = Colors.black.withValues(alpha: .3)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * k),
      )
      ..drawCircle(c, 31 * k, Paint()..color = p.paper)
      ..drawCircle(
        c,
        31 * k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * k
          ..color = p.cta,
      )
      ..drawCircle(
        c,
        22 * k,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.buanGradStart, p.buanGradEnd],
          ).createShader(Rect.fromCircle(center: c, radius: 22 * k)),
      );
    final tri = Path()
      ..moveTo(c.dx - 6 * k, c.dy - 9.5 * k)
      ..lineTo(c.dx + 9 * k, c.dy)
      ..lineTo(c.dx - 6 * k, c.dy + 9.5 * k)
      ..close();
    canvas.drawPath(tri, Paint()..color = p.coinMark);
  }

  @override
  bool shouldRepaint(_WheelPainter o) => o.slices != slices || o.p != p;
}

/// Üstteki ibre: altın damla, beyaz kenar, gölgeli; ucu çarka bakar.
class _PointerPainter extends CustomPainter {
  _PointerPainter(this.p);

  final AppPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w * .42;
    final head = Offset(w / 2, r + 1);
    // Uçtan başa teğet: sol teğet noktasından tepeden geçip sağ teğete yay.
    final alpha = math.acos(r / (h - head.dy));
    final path = Path()
      ..moveTo(w / 2, h)
      ..arcTo(Rect.fromCircle(center: head, radius: r), math.pi / 2 + alpha, 2 * math.pi - 2 * alpha, false)
      ..close();
    canvas
      ..drawPath(
        path.shift(Offset(0, h * .05)),
        Paint()
          ..color = Colors.black.withValues(alpha: .4)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .08),
      )
      ..drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(p.cta, p.paper, .25)!, p.cta],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * .07
          ..strokeJoin = StrokeJoin.round
          ..color = p.paper,
      )
      ..drawCircle(head, r * .34, Paint()..color = p.paper);
  }

  @override
  bool shouldRepaint(_PointerPainter o) => o.p != p;
}
