import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import 'motion.dart';

/// Sonsuz BUAN coin yağmuru (16 jeton, 1,6–3 sn, Y ekseninde döner).
/// Hareketi azalt → çizilmez.
class CoinRain extends StatefulWidget {
  const CoinRain({super.key});

  @override
  State<CoinRain> createState() => _CoinRainState();
}

class _CoinRainState extends State<CoinRain> with SingleTickerProviderStateMixin {
  Ticker? _ticker;

  /// Geçen süre (sn). Jetonlar yeniden kurulmaz: [_RainFlow] her karede yalnız katman konumlarını taşır.
  final _t = ValueNotifier<double>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!context.reduceMotion && _ticker == null) {
      _ticker = createTicker((e) => _t.value = e.inMicroseconds / 1e6)..start();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return const SizedBox.shrink();
    // Yağmur kendi katmanında: altındaki kart, ışık ve toplam her karede yeniden çizilmez.
    return IgnorePointer(
      child: RepaintBoundary(
        child: Flow(
          delegate: _RainFlow(_t),
          children: [for (var i = 0; i < 16; i++) RepaintBoundary(child: BuanCoin(size: 18.0 + (i % 4) * 8, ring: true))],
        ),
      ),
    );
  }
}

class _RainFlow extends FlowDelegate {
  _RainFlow(this.t) : super(repaint: t);

  final ValueListenable<double> t;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => constraints.loosen();

  @override
  void paintChildren(FlowPaintingContext context) {
    final sx = context.size.width / 393;
    final h = context.size.height;
    for (var i = 0; i < context.childCount; i++) {
      final dur = 1.6 + (i % 5) * .35;
      final delay = (i * .19) % 1.5;
      final local = t.value - delay;
      if (local < 0) continue;
      final f = (local % dur) / dur;
      final c = context.getChildSize(i)!.center(Offset.zero);
      // Y ekseninde dönüş jetonun ortası çevresinde.
      final m = Matrix4.translationValues(((i * 47) % 370) * sx + c.dx, -80 + (h + 80) * f + c.dy, 0)
        ..rotateY(f * 4 * math.pi)
        ..translateByDouble(-c.dx, -c.dy, 0, 1);
      context.paintChild(i, transform: m);
    }
  }

  @override
  bool shouldRepaint(_RainFlow old) => old.t != t;
}

/// Haptik eşikleri: zaman çizelgesinde geçilince bir kez titreşir.
class HapticCues {
  HapticCues(this.cues);

  final List<(double, Future<void> Function())> cues;
  double _last = -1;

  void at(double seconds) {
    for (final (s, f) in cues) {
      if (_last < s && seconds >= s) f();
    }
    _last = seconds;
  }

  void reset() => _last = -1;

  static HapticCues summit() => HapticCues([(1.5, Haptics.heavy), (3.1, Haptics.medium), (3.6, Haptics.medium), (4.1, Haptics.medium)]);
}

/// Kart zaman çizelgesi (sn → değer) yardımcıları, cubic-bezier(.2,.8,.2,1).
double summitSeg(double seconds, double a, double b, [Curve curve = onbCurve]) =>
    curve.transform(((seconds - a) / (b - a)).clamp(0.0, 1.0));
