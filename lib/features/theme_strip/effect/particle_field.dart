import 'dart:math' as math;
import 'dart:ui';

/// Temanın efekti; API kodu `efekt`.
enum ThemeEffect {
  snow('kar'),
  confetti('konfeti');

  const ThemeEffect(this.code);

  final String code;

  static ThemeEffect? byCode(Object? code) => values.where((e) => e.code == code).firstOrNull;
}

/// Düşen tane. Hızlar 60 kare/sn'deki kare başınadır (sitedeki değerler), [ParticleField.advance] süreye göre ilerletir.
class Particle {
  Particle({
    required this.at,
    required this.size,
    required this.velocity,
    required this.sway,
    required this.angle,
    required this.spin,
    required this.opacity,
    required this.tone,
  });

  Offset at;

  /// Karda çap; konfetide dikdörtgen.
  final Size size;
  final Offset velocity;
  final double sway, spin, opacity;
  double angle;

  /// Konfeti rengi: 0 ana, 1 ikincil, 2 vurgu.
  final int tone;
}

/// Ekranı kaplayan taneler; sayı ve hızlar sitedekiyle aynı (sözleşme §6).
class ParticleField {
  ParticleField(this.effect, this.area, [math.Random? random]) : _random = random ?? math.Random() {
    final width = area.width;
    final count = switch (effect) {
      ThemeEffect.snow => (width / 24).round().clamp(18, 56),
      ThemeEffect.confetti => math.min((width / 30).round(), 28),
    };
    particles = [for (var i = 0; i < count; i++) _make()];
  }

  final ThemeEffect effect;
  final Size area;
  final math.Random _random;
  late final List<Particle> particles;

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  Particle _make() {
    final at = Offset(_between(0, area.width), _between(0, area.height));
    final angle = _between(0, 2 * math.pi);
    if (effect == ThemeEffect.confetti) {
      return Particle(
        at: at,
        size: Size(_between(6, 12), _between(3, 6)),
        velocity: Offset(_between(-.2, .2), _between(.3, .9)),
        sway: .2,
        angle: angle,
        spin: _between(-.025, .025),
        opacity: .7,
        tone: _random.nextInt(3),
      );
    }
    // Derinlik: 0 uzak, 1 yakın; karesi alındığı için küçük ve yavaş taneler çoğunluktadır.
    final depth = math.pow(_random.nextDouble(), 2).toDouble();
    return Particle(
      at: at,
      size: Size.square(2 * (1.3 + 3.4 * depth)),
      velocity: Offset(_between(.05, .15), .25 + .55 * depth + _between(0, .1)),
      sway: .15 + .25 * depth,
      angle: angle,
      spin: _between(.006, .016),
      opacity: .55 + .4 * depth,
      tone: 0,
    );
  }

  /// [elapsed] kadar ilerletir. Uzun aradan sonra (sekme gizliydi) taneler sıçramasın diye en çok 3 kare.
  void advance(Duration elapsed) {
    final frames = math.min(elapsed.inMicroseconds / (Duration.microsecondsPerSecond / 60), 3.0);
    for (final p in particles) {
      p.angle += p.spin * frames;
      var x = p.at.dx + (p.velocity.dx + math.sin(p.angle) * p.sway) * frames;
      var y = p.at.dy + p.velocity.dy * frames;
      final margin = p.size.longestSide;
      if (y > area.height + margin) {
        y = -margin;
        x = _between(0, area.width);
      }
      if (x > area.width + margin) x = -margin;
      if (x < -margin) x = area.width + margin;
      p.at = Offset(x, y);
    }
  }
}
