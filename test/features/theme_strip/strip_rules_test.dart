import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:bbb_genclik_kulubu_app/core/theme/brand_colors.dart';
import 'package:bbb_genclik_kulubu_app/data/models/theme/theme_strip.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/data/strip_art.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/strip_colors.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/strip_layout.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/strip_path.dart';
import 'package:flutter_test/flutter_test.dart';

import 'strip_fixtures.dart';

ThemeStrip _strip(Map<String, dynamic> json) => ThemeStrip.parse(json)!;

void main() {
  group('yanıt', () {
    test('etkin tema yoksa ya da yanıt beklenmedikse null', () {
      for (final body in [
        null,
        'x',
        <String, dynamic>{},
        {'hazirTema': null, 'cssDegiskenleri': <String, dynamic>{}},
      ]) {
        expect(ThemeStrip.parse(body), isNull);
      }
    });

    test('metin alanları hiç yoksa boş sayılır; saklanan kopya aynıdır', () {
      final s = _strip({
        'hazirTema': {'kod': '23-nisan', 'sus': 'balon', 'bitis': '2027-01-03T21:00:00Z'},
      });
      expect((s.title, s.subtitle, s.plain, s.bandImage, s.primary), ('', '', false, null, null));
      expect(s.endsAt, DateTime.utc(2027, 1, 3, 21));
      expect(ThemeStrip.parse(s.toJson()), s);
      // Renk yanıtta yoksa katalogdaki rengi.
      expect(StripColors.of(s).ground, const Color(0xFFC8102E));
    });

    test('yalnız boşluk olan metin yok sayılır; başka adresteki bant görseli kullanılmaz', () {
      final s = _strip(themeJson(title: '  ', band: 'https://baska.test/a.png'));
      expect(s.title, '');
      expect(s.bandImage, isNull);
    });
  });

  group('karar tablosu', () {
    (StripKind, String?) plan(Map<String, dynamic> json) {
      final p = stripPlan(_strip(json));
      return (p.kind, p.ornament);
    }

    test('sıra: bant görseli, mahya, süs ve metin, çizgi', () {
      const band = '/api/v1/medya/1/icerik?boy=1600';
      expect(plan(themeJson(code: 'ramazan-ayi', band: band, title: 'x')), (StripKind.band, null));
      expect(plan(themeJson(code: 'ramazan-ayi', ornament: 'mahya', title: 'x')), (StripKind.mahya, null));
      expect(plan(themeJson(code: 'ramazan-bayrami', ornament: 'hilal')), (StripKind.mahya, null));
      expect(plan(themeJson(title: 'x')), (StripKind.content, 'balon'));
      expect(plan(themeJson()), (StripKind.content, 'balon'));
      expect(plan(themeJson(ornament: 'sade', subtitle: 'x')), (StripKind.content, null));
      expect(plan(themeJson(ornament: 'sade')), (StripKind.line, null));
    });

    test('tanınmayan süs: metin varsa süssüz şerit, yoksa çizgi', () {
      expect(plan(themeJson(ornament: 'yeni-kod', title: 'x')), (StripKind.content, null));
      expect(plan(themeJson(ornament: 'yeni-kod')), (StripKind.line, null));
    });

    test('bütün süs kodları: normalde çizilir, anma temasında yalnız üçü', () {
      for (final code in (stripDoc['susKodlari'] as List).cast<String>()) {
        expect(plan(themeJson(ornament: code, title: 'x')).$2, code == 'sade' ? null : code, reason: code);
        final plainDrawn = const {'abide', 'yarim-bayrak', 'defne'}.contains(code);
        expect(plan(themeJson(ornament: code, title: 'x', plain: true)).$2, plainDrawn ? code : null, reason: code);
      }
    });

    test('ölçü eşikleri şeridin genişliğine bakar', () {
      double side(double w, bool t) => StripMetrics(w).side(hasText: t);
      expect([for (final w in [1000.0, 999.0, 759.0, 639.0, 320.0]) side(w, true)], [240, 156, 104, 68, 68]);
      expect([for (final w in [1000.0, 639.0, 339.0]) side(w, false)], [240, 156, 104]);
    });
  });

  test('renkler: bütün hazır temalarda belgedeki değerlerle birebir', () {
    String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    expect(catalog, isNotEmpty);
    for (final t in catalog) {
      final c = StripColors.of(catalogStrip(t['kod'] as String));
      expect(
        {'zemin': hex(c.ground), 'metin': hex(c.text), 'govde': hex(c.body), 'detay': hex(c.detail)},
        t['seritRenkleri'],
        reason: '${t['kod']}',
      );
      // Site uyumlu kontrast: metin zeminde okunur.
      expect(ColorMath.contrast(c.text, c.ground), greaterThanOrEqualTo(4.5), reason: '${t['kod']}');
    }
  });

  test('çizim verisi: bütün motifler, mahyalar ve parçalar çözülür; ışıklar kutunun içinde', () {
    final art = StripArt.instance;
    for (final code in (stripDoc['motifler'] as Map).keys.cast<String>()) {
      for (final shape in art.motif(code)) {
        final bounds = shape.shape.path.getBounds();
        expect(shape.shape.dots.isNotEmpty || bounds.longestSide > 0, isTrue, reason: code);
        // Kutu yayların kontrol noktalarını da sayar, çizimden büyüktür.
        expect(bounds.longestSide, lessThan(36), reason: '$code $bounds');
      }
    }
    for (final code in ['ramazan-ayi', 'ramazan-bayrami']) {
      for (final wide in [true, false]) {
        final m = art.mahya(code, wide: wide);
        expect(m.label, isNotEmpty);
        for (var i = 0; i < m.lights.length; i += 2) {
          expect(Rect.fromLTWH(0, 0, m.width, 72).contains(Offset(m.lights[i], m.lights[i + 1])), isTrue);
        }
      }
    }
    expect(art.flag.length, 4);
    expect(art.monument.length, 2);
  });

  test('path: tanınmayan komut hatadır; göreli komutlar', () {
    expect(() => StripPath.parse('M0 0S1 1 2 2'), throwsFormatException);
    expect(StripPath.parse('M2 3h4V9H2Z').path.getBounds(), const Rect.fromLTRB(2, 3, 6, 9));
    expect(StripPath.parse('M1 1h0M5 1h0').dots, const [Offset(1, 1), Offset(5, 1)]);
  });

  group('ay yıldız (ortak karar 0090): oranlar çizilen path\'ten ölçülür', () {
    void check(Path path, double g) {
      final contours = [
        for (final m in path.computeMetrics())
          [for (var i = 0; i < 20000; i++) m.getTangentForOffset(m.length * i / 20000)!.position / g],
      ];
      expect(contours.length, 2);
      final [crescent, star] = contours;
      const eps = .001;
      // Dış daire: merkez 0, yarıçap 0,25. İç daire: merkez 0,0625, yarıçap 0,2. Hilalin her noktası birindedir.
      const inner = Offset(.0625, 0);
      var onOuter = 0, onInner = 0;
      for (final p in crescent) {
        final outer = (p.distance - .25).abs() < eps, isInner = ((p - inner).distance - .2).abs() < eps;
        expect(outer || isInner, isTrue, reason: '$p');
        if (outer) onOuter++;
        if (isInner) onInner++;
      }
      expect(onOuter, greaterThan(8000));
      expect(onInner, greaterThan(6000));
      expect(crescent.map((p) => p.dx).reduce(math.min), closeTo(-.25, eps));
      // Uçlar: hilalin en sağdaki noktaları.
      for (final sign in [1, -1]) {
        final tip = crescent.where((p) => p.dy * sign > 0).reduce((a, b) => a.dx > b.dx ? a : b);
        expect(tip.dx, closeTo(.21125, eps));
        expect(tip.dy, closeTo(.13369 * sign, eps));
      }
      // Yıldız: merkez 0,32292; dış yarıçap 0,125; iç yarıçap × 0,381966; bir ucu sola bakar.
      const centre = Offset(.32292, 0);
      final radii = [for (final p in star) (p - centre).distance];
      expect(radii.reduce(math.max), closeTo(.125, eps));
      expect(radii.reduce(math.min), closeTo(.125 * .381966, eps));
      final left = star.reduce((a, b) => a.dx < b.dx ? a : b);
      expect(left.dx, closeTo(.32292 - .125, eps));
      expect(left.dy, closeTo(0, eps));
      final tips = star.where((p) => (p - centre).distance > .1245).map((p) => ((p - centre).direction * 180 / math.pi).round());
      expect({for (final a in tips) ((a + 360) % 72 - 36).abs() <= 2 ? (a + 360) % 360 ~/ 72 : -1}, {0, 1, 2, 3, 4});
    }

    test('amblem', () => check(StripArt.instance.emblem, 92));

    test('10 Kasım bayrağı: bayrak 1,5 × 1, ayın merkezi göndere 0,5 G', () {
      final flag = StripArt.instance.flag;
      final cloth = flag[2].$1.getBounds();
      expect(cloth.size, const Size(51, 34));
      check(flag[3].$1.shift(-(cloth.centerLeft + Offset(cloth.height / 2, 0))), 34);
    });

    test('çizen kodda aynalama, döndürme ve yön bilgisi yok', () {
      final code = File('lib/features/theme_strip/widgets/strip_painters.dart').readAsStringSync();
      for (final banned in ['rotate(', 'skew(', 'TextDirection', 'scale(-', 'Matrix4', 'transform(']) {
        expect(code.contains(banned), isFalse, reason: banned);
      }
    });
  });
}
