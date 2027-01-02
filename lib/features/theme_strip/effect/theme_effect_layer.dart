import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../theme_strip_controller.dart';
import 'particle_field.dart';

/// Ana sayfanın üstünde temanın kar ya da konfeti efekti. Dokunmayı geçirir, ekran okuyucudan gizlidir. "Hareketi azalt"
/// ve Kolay Modda çalışmaz; sayfa görünmezken durur. Kapatma düğmesi şerittedir ([EffectOffButton]).
class ThemeEffectLayer extends StatelessWidget {
  const ThemeEffectLayer({super.key, required this.enabled, required this.child});

  /// Şeridin (kapatma düğmesinin) olmadığı görünümde false.
  final bool enabled;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = optionalThemeStripController();
    if (controller == null) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final effect = !enabled || context.reduceMotion ? null : controller.effect;
            if (effect == null) return const SizedBox.shrink();
            final strip = controller.strip!;
            final p = context.palette;
            return IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: LayoutBuilder(
                    builder: (context, c) => _Particles(
                      key: ValueKey((effect, c.biggest)),
                      effect: effect,
                      area: c.biggest,
                      colors: [strip.primary ?? p.primary, strip.secondary ?? p.secondary, strip.accent ?? p.cta],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Particles extends StatefulWidget {
  const _Particles({super.key, required this.effect, required this.area, required this.colors});

  final ThemeEffect effect;
  final Size area;
  final List<Color> colors;

  @override
  State<_Particles> createState() => _ParticlesState();
}

class _ParticlesState extends State<_Particles> with SingleTickerProviderStateMixin {
  late final _field = ParticleField(widget.effect, widget.area);
  final _frame = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      _field.advance(elapsed - _last);
      _last = elapsed;
      _frame.value++;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: widget.area,
    painter: _ParticlePainter(_field, widget.colors, _frame),
  );
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter(this.field, this.colors, Listenable frame) : super(repaint: frame);

  final ParticleField field;
  final List<Color> colors;

  static const _snow = Color(0xFFFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
    for (final p in field.particles) {
      if (field.effect == ThemeEffect.snow) {
        fill.color = _snow.withValues(alpha: p.opacity);
        // Açık zeminde beyaz tane görünsün diye ince renkli kenar.
        edge.color = colors[0].withValues(alpha: p.opacity * .45);
        canvas
          ..drawCircle(p.at, p.size.width / 2, fill)
          ..drawCircle(p.at, p.size.width / 2, edge);
        continue;
      }
      fill.color = colors[p.tone].withValues(alpha: p.opacity);
      canvas
        ..save()
        ..translate(p.at.dx, p.at.dy)
        ..rotate(p.angle)
        ..drawRect(Rect.fromCenter(center: Offset.zero, width: p.size.width, height: p.size.height), fill)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.field != field || old.colors != colors;
}
