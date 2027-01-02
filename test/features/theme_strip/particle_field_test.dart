import 'dart:math';
import 'dart:ui';

import 'package:bbb_genclik_kulubu_app/features/theme_strip/effect/particle_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int count(ThemeEffect e, double w) => ParticleField(e, Size(w, 800), Random(1)).particles.length;

  test('tane sayısı ekran genişliğine göre, sınırlar içinde', () {
    expect([for (final w in [320.0, 600.0, 2000.0]) count(ThemeEffect.snow, w)], [18, 25, 56]);
    expect([for (final w in [390.0, 600.0, 2000.0]) count(ThemeEffect.confetti, w)], [13, 20, 28]);
  });

  test('taneler süreye göre iner, uzun aradan sonra sıçramaz, alttan çıkan üstten döner', () {
    for (final e in ThemeEffect.values) {
      final f = ParticleField(e, const Size(390, 800), Random(2));
      final before = [for (final p in f.particles) p.at];
      f.advance(const Duration(minutes: 5));
      for (final (i, p) in f.particles.indexed) {
        if (p.at.dy >= before[i].dy) expect(p.at.dy - before[i].dy, lessThanOrEqualTo(3));
      }
      for (var i = 0; i < 60 * 60; i++) {
        f.advance(const Duration(microseconds: 16667));
      }
      for (final p in f.particles) {
        expect(p.at.dx, inInclusiveRange(-13, 403));
        expect(p.at.dy, inInclusiveRange(-13, 813));
      }
    }
  });
}
