import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/brand_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.2 AA renk kontrastı: metin tonları ≥ 4,5:1 (1.4.3), bileşen sınırı / durum göstergesi ≥ 3:1 (1.4.11).
/// Açık ve koyu temada, tasarımın birlikte kullandığı her çift için.
void main() {
  double c(Color a, Color b) => ColorMath.contrast(a, b);

  for (final (name, p) in [('açık', AppPalette.light), ('koyu', AppPalette.dark)]) {
    group('$name tema', () {
      test('metin tonları zeminlerde ve yumuşak tonlarda ≥ 4,5:1', () {
        final surfaces = {'bg': p.bg, 'sf': p.sf, 'sf2': p.sf2};
        final texts = {'ink': p.ink, 'mut': p.mut, 'teal': p.teal, 'accentText': p.accentText};
        for (final t in texts.entries) {
          for (final s in surfaces.entries) {
            expect(c(t.value, s.value), greaterThanOrEqualTo(4.5), reason: '${t.key} / ${s.key}');
          }
        }
        final pairs = <String, (Color, Color)>{
          'grnT/grnS': (p.grnT, p.grnS),
          'purT/purS': (p.purT, p.purS),
          'pinkT/pinkS': (p.pinkT, p.pinkS),
          'teal/tealS': (p.teal, p.tealS),
          'successText/successSoft': (p.successText, p.successSoft),
          'warningText/warningSoft': (p.warningText, p.warningSoft),
          'errorText/errorSoft': (p.errorText, p.errorSoft),
          'errorText/sf': (p.errorText, p.sf),
          'onCta/cta': (p.onCta, p.cta),
          'onBuan/buanFill': (p.onBuan, p.buanFill),
          'onHot/hotFill': (p.onHot, p.hotFill),
          'onChip/chip': (p.onChip, p.chip),
          'onNight/night': (p.onNight, p.night),
          for (final (i, tile) in [p.tile1, p.tile2, p.tile3, p.tile4, p.tile5, p.tile6].indexed)
            'onTile/tile${i + 1}': (p.onTile, tile),
          for (final (k, soft) in [('tealS', p.tealS), ('grnS', p.grnS), ('purS', p.purS), ('yelS', p.yelS), ('pinkS', p.pinkS)])
            'mut/$k': (p.mut, soft),
        };
        for (final e in pairs.entries) {
          expect(c(e.value.$1, e.value.$2), greaterThanOrEqualTo(4.5), reason: e.key);
        }
      });

      test('bileşen sınırı (giriş alanı, onay kutusu, anahtar, seçili sekme) ≥ 3:1', () {
        for (final (k, bg) in [('bg', p.bg), ('sf', p.sf), ('sf2', p.sf2)]) {
          expect(c(p.borderStrong, bg), greaterThanOrEqualTo(3), reason: 'borderStrong / $k');
        }
        // Açık anahtar ve odak halkası (turkuaz) yüzeyde.
        expect(c(p.teal, p.sf), greaterThanOrEqualTo(3), reason: 'teal / sf');
        expect(c(p.teal, p.bg), greaterThanOrEqualTo(3), reason: 'teal / bg');
      });
    });
  }

  test('giriş alanı çerçevesi temada ≥ 3:1 rengi kullanır', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final p = theme.extension<AppPalette>()!;
      final border = theme.inputDecorationTheme.border! as WidgetStateInputBorder;
      final idle = border.resolve(<WidgetState>{}) as OutlineInputBorder;
      expect(idle.borderSide.color, p.borderStrong);
      final focused = border.resolve({WidgetState.focused}) as OutlineInputBorder;
      expect(c(focused.borderSide.color, p.sf), greaterThanOrEqualTo(3));
    }
  });
}
