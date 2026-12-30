import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/brand_colors.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/card_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Üye kartının renkleri: kodlar API ile, değerler siteyle ortak.
void main() {
  test('yedi kod, seçicideki sırayla; bilinmeyen ya da boş kod Bursa yeşili', () {
    expect(CardColor.values.map((c) => c.code), ['BURSA', 'BEYAZ', 'MOR', 'TURKUAZ', 'LACIVERT', 'MERCAN', 'GECE']);
    for (final c in CardColor.values) {
      expect(CardColor.fromCode(c.code), c);
    }
    for (final v in [null, '', 'bursa', 'PEMBE', 3]) {
      expect(CardColor.fromCode(v), CardColor.bursa, reason: '$v');
    }
    expect({for (final c in CardColor.values) c.palette}, hasLength(7));
  });

  test('gradyan CSS 160° ile aynı: uçlar köşelerden geçen dikmelerde', () {
    // 353×210 kutuda CSS çizgisinin yarısı: (|w·sin| + |h·cos|) / 2 = 159,04 px.
    final end = CardPalette.bursa.gradient(353 / 210).end as Alignment;
    expect(end.x * 353 / 2, closeTo(54.4, .1));
    expect(end.y * 210 / 2, closeTo(149.4, .1));
  });

  // Yazının altına gelebilen zeminler: gradyanın iki ucu, üstünde blob ya da üçgen, en üstte parlamanın en açık yeri.
  // Üst blob marka başlığının (el yazısı) altına inmez; alt blob yalnız ad ve kodun, üçgen yalnız uzun adın altında.
  for (final c in CardColor.values) {
    test('${c.code}: yazılar zeminde ≥ 4,5:1, arka yüzde beyaz yazı ≥ 4,5:1', () {
      final k = c.palette;
      Color over(Color top, double a, Color base) => Color.alphaBlend(top.withValues(alpha: a), base);
      for (final base in [k.start, k.end]) {
        final grounds = {
          'zemin': base,
          'üst blob': over(k.topBlob, k.topBlobOpacity, base),
          'alt blob': over(k.bottomBlob, k.bottomBlobOpacity, base),
          'üçgen': over(k.triangle, .9, over(k.topBlob, k.topBlobOpacity, base)),
        };
        for (final g in grounds.entries) {
          final lit = over(const Color(0xFFFFFFFF), .28 * k.sheen, g.value);
          expect(ColorMath.contrast(k.on, lit), greaterThanOrEqualTo(4.5), reason: 'yazı / ${g.key}');
        }
        expect(ColorMath.contrast(k.script, over(const Color(0xFFFFFFFF), .28 * k.sheen, base)), greaterThanOrEqualTo(4.5), reason: 'el yazısı');
      }
      expect(ColorMath.contrast(AppPalette.light.paper, k.back), greaterThanOrEqualTo(4.5), reason: 'arka yüz');
    });
  }
}
