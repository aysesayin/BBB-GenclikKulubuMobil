import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart' show MotionX;
import '../data/word_rules.dart';

/// Durumun şekil işaretlerini çizer: isabette sağ üst köşe üçgeni, "var"da noktalı iç çerçeve.
/// Ağaç her durumda aynı kalır (alttaki kutunun renk geçişi kesilmesin); [animate] ise durum değişince işaret
/// kısa bir solmayla gelir (ilk çizimde ve "Hareketi azalt"ta hemen).
class WordStateDecoration extends StatefulWidget {
  const WordStateDecoration({super.key, required this.state, required this.radius, required this.child, this.animate = false});

  final LetterState? state;
  final double radius;
  final Widget child;
  final bool animate;

  @override
  State<WordStateDecoration> createState() => _WordStateDecorationState();
}

class _WordStateDecorationState extends State<WordStateDecoration> with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(vsync: this, duration: AppDurations.fast, value: 1);

  @override
  void didUpdateWidget(WordStateDecoration old) {
    super.didUpdateWidget(old);
    if (old.state == widget.state) return;
    if (widget.animate && !context.reduceMotion) {
      _fade.forward(from: 0);
    } else {
      _fade.value = 1;
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = widget.state;
    final marked = s != null && s != LetterState.absent;
    return AnimatedBuilder(
      animation: _fade,
      child: widget.child,
      builder: (context, child) => CustomPaint(
        foregroundPainter: marked ? _StateMarkPainter(state: s, color: p.onTile, radius: widget.radius, opacity: _fade.value) : null,
        child: child,
      ),
    );
  }
}

class _StateMarkPainter extends CustomPainter {
  _StateMarkPainter({required this.state, required this.color, required this.radius, required this.opacity});

  final LetterState state;
  final Color color;
  final double radius, opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final unit = size.shortestSide;
    if (state == LetterState.hit) {
      // Sağ üst köşede küçük dolu üçgen.
      final m = (unit * .3).clamp(6.0, 16.0);
      final inset = (unit * .08).clamp(2.0, 5.0);
      final path = Path()
        ..moveTo(size.width - inset - m, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + m)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .7 * opacity));
      return;
    }
    // "Var": içten noktalı çerçeve.
    final inset = (unit * .09).clamp(2.5, 5.0);
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, inset, size.width - 2 * inset, size.height - 2 * inset),
      Radius.circular((radius - inset).clamp(2.0, math.max(2.0, radius))),
    );
    final paint = Paint()..color = color.withValues(alpha: .75 * opacity);
    final dot = (unit * .045).clamp(1.2, 2.4);
    final metric = (Path()..addRRect(r)).computeMetrics().first;
    final step = dot * 3.2;
    for (var d = 0.0; d < metric.length; d += step) {
      final t = metric.getTangentForOffset(d);
      if (t != null) canvas.drawCircle(t.position, dot, paint);
    }
  }

  @override
  bool shouldRepaint(_StateMarkPainter old) =>
      old.state != state || old.color != color || old.radius != radius || old.opacity != opacity;
}
