import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/brand_colors.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_color_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_app_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tema rengi: panelden ya da kişiden gelen renkten açık / koyu palet tonları (WCAG AA) ve sitenin `GET tema` yanıtı.
void main() {
  double c(Color a, Color b) => ColorMath.contrast(a, b);
  const aa = ColorMath.minContrast;

  /// Ana rengin türettiği tonlar her zeminde okunur: dolgu koyu metinle, yazı tonu sayfa / kart / yumuşak zeminde.
  void expectReadablePrimary(AppPalette p, String why) {
    expect(c(p.primary, p.onTile), greaterThanOrEqualTo(aa), reason: '$why: dolgu üstünde koyu metin');
    expect(p.tealB, p.primary, reason: why);
    for (final (name, bg) in [('bg', p.bg), ('sf', p.sf), ('tealS', p.tealS)]) {
      expect(c(p.teal, bg), greaterThanOrEqualTo(aa), reason: '$why: yazı tonu $name üstünde');
    }
    if (p.isDark) {
      expect(c(p.teal, p.sf2), greaterThanOrEqualTo(aa), reason: '$why: koyuda sf2 üstünde');
    } else {
      expect(c(p.teal, p.paper), greaterThanOrEqualTo(aa), reason: '$why: düğmede beyaz metin (onPrimary)');
    }
  }

  group('BrandColors', () {
    test('tasarımdaki varsayılan renkler boş sayılır: elle ayarlı palet aynen kalır', () {
      final defaults = BrandColors(primary: AppPalette.light.primary, secondary: AppPalette.light.secondary, accent: AppPalette.light.cta);
      expect(defaults.isEmpty, isTrue);
      expect(defaults, BrandColors.none);
      expect(identical(defaults.applyTo(AppPalette.light), AppPalette.light), isTrue);
      expect(identical(BrandColors.none.applyTo(AppPalette.dark), AppPalette.dark), isTrue);
      expect(BrandColors.fromHex(primary: '#2bb3c0', accent: '#F5A800').isEmpty, isTrue);
    });

    test('yalnız #rrggbb kabul edilir; JSON gidiş-dönüş', () {
      expect(BrandColors.parseHex('#1e3a8a'), const Color(0xFF1E3A8A));
      expect(BrandColors.parseHex(' #1E3A8A '), const Color(0xFF1E3A8A));
      for (final bad in [null, '', 'red', '#fff', '#1e3a8a00', '1e3a8a', 12, '#gg0000']) {
        expect(BrandColors.parseHex(bad), isNull, reason: '$bad');
      }
      final b = BrandColors.fromHex(primary: '#1e3a8a', secondary: 'yeşil', accent: '#7c2d12');
      expect(b.secondary, isNull);
      expect(b.toJson(), {'primary': '#1E3A8A', 'accent': '#7C2D12'});
      expect(BrandColors.fromJson(b.toJson()), b);
      expect(BrandColors.fromJson(null), BrandColors.none);
      expect(b.withPrimary(null), BrandColors(accent: const Color(0xFF7C2D12)));
    });

    test('hazır renklerin hepsi açık ve koyu temada okunur; açıkta dolgu seçilen rengin kendisi', () {
      for (final choice in ThemeColorChoice.values) {
        final b = BrandColors(primary: choice.color);
        final light = b.applyTo(AppPalette.light);
        expect(light.primary, choice.color, reason: '${choice.name}: dolgu açılmadan okunur olmalı');
        expectReadablePrimary(light, '${choice.name} açık');
        expectReadablePrimary(b.applyTo(AppPalette.dark), '${choice.name} koyu');
      }
    });

    test('panelden gelen koyu renk: dolgu açılır, yazı tonu rengin kendisi; vurgu ve ikincil de okunur', () {
      final b = BrandColors.fromHex(primary: '#1e3a8a', secondary: '#14532d', accent: '#7c2d12');
      final light = b.applyTo(AppPalette.light);
      expectReadablePrimary(light, 'lacivert açık');
      expect(light.teal, const Color(0xFF1E3A8A), reason: 'zaten koyu: koyulaşmaz');
      expect(light.primary, isNot(const Color(0xFF1E3A8A)), reason: 'koyu metin okunsun diye açılır');
      expectReadablePrimary(b.applyTo(AppPalette.dark), 'lacivert koyu');

      for (final p in [light, b.applyTo(AppPalette.dark)]) {
        expect(c(p.secondary, p.onTile), greaterThanOrEqualTo(aa));
        expect(c(p.cta, p.onCta), greaterThanOrEqualTo(aa), reason: 'CTA düğmesinin metni');
        expect(c(p.accentText, p.bg), greaterThanOrEqualTo(aa));
        expect(c(p.accentText, p.sf), greaterThanOrEqualTo(aa));
        expect(c(p.heroStart, p.isDark ? p.onNight : p.onTile), greaterThanOrEqualTo(aa), reason: 'hero üstündeki metin');
      }
    });

    test('anlam taşıyan yeşil ve sarı tonları ile diğer tokenlar değişmez', () {
      final b = BrandColors.fromHex(primary: '#a57bea', secondary: '#e0609a', accent: '#4a9ff5');
      for (final base in [AppPalette.light, AppPalette.dark]) {
        final p = b.applyTo(base);
        expect([p.grn, p.grnT, p.grnS, p.yel, p.yelS, p.success, p.error, p.buanFill, p.onCta, p.onTile, p.logoA, p.logoB, p.bg, p.ink],
            [base.grn, base.grnT, base.grnS, base.yel, base.yelS, base.success, base.error, base.buanFill, base.onCta, base.onTile, base.logoA, base.logoB, base.bg, base.ink]);
        expect(p.isDark, base.isDark);
        expect(p.secondary, isNot(base.secondary));
        expect(p.cta, isNot(base.cta));
      }
    });

    test('açık temada site ile aynı formül: yumuşak zemin %86 beyaz, gölge %28 siyah', () {
      // bbb-bbbgenclikkulubu TemaPaleti.CssDegiskenleri varsayılan renklerle tasarımın elle seçtiği tonları verir.
      expect(ColorMath.mix(AppPalette.light.primary, const Color(0xFFFFFFFF), .86), AppPalette.light.tealS);
      expect(ColorMath.mix(AppPalette.light.cta, const Color(0xFF000000), .28), AppPalette.light.ctaShadow);
      expect(ColorMath.mix(AppPalette.light.cta, const Color(0xFFFFFFFF), .86), AppPalette.light.yelS);
    });
  });

  group('AppTheme', () {
    test('renkler temaya ve etkileşim kurallarına geçer; aynı renkler için tema yeniden kurulmaz', () {
      expect(identical(AppTheme.lightFor(BrandColors.none), AppTheme.light), isTrue);
      expect(identical(AppTheme.darkFor(BrandColors.none), AppTheme.dark), isTrue);

      final b = BrandColors(primary: ThemeColorChoice.purple.color);
      final light = AppTheme.lightFor(b);
      final p = light.extension<AppPalette>()!;
      expect(p.primary, ThemeColorChoice.purple.color);
      expect(light.colorScheme.primary, p.teal);
      expect(light.extension<AppInteraction>()!.focusRing, p.teal, reason: 'odak halkası');
      expect(light.textSelectionTheme.cursorColor, p.teal);
      expect(identical(AppTheme.lightFor(BrandColors(primary: ThemeColorChoice.purple.color)), light), isTrue);

      final dark = AppTheme.darkFor(b);
      expect(dark.brightness, Brightness.dark);
      expect(dark.extension<AppPalette>()!.teal, b.applyTo(AppPalette.dark).teal);
    });
  });

  group('LiveAppService.siteThemeFrom (GET tema)', () {
    test('canlıdaki yanıt (yalnız varsayılan vurgu) → uygulamanın kendi paleti', () {
      final body = {
        'renkler': {'vurgu': '#f5a800'},
        'tipografi': <String, dynamic>{},
        'logo': '/api/v1/medya/x/icerik',
        'cssDegiskenleri': {
          '--c-cta': '#f5a800',
          '--c-cta-shadow': '#b07900',
          '--c-cta-soft': '#fef3db',
          '--c-cta-text': '#936500',
          '--c-on-cta': '#1e1b2e',
        },
      };
      expect(LiveAppService.siteThemeFrom(body), BrandColors.none);
    });

    test('panelde değişen renkler sitenin uyguladığı CSS değişkenlerinden okunur', () {
      final body = {
        'renkler': {'ana': '#1e3a8a', 'ikincil': '#14532d', 'vurgu': 'bozuk'},
        'cssDegiskenleri': {'--c-primary': '#1e3a8a', '--c-primary-text': '#1e3a8a', '--c-secondary': '#14532d'},
      };
      expect(
        LiveAppService.siteThemeFrom(body),
        BrandColors(primary: const Color(0xFF1E3A8A), secondary: const Color(0xFF14532D)),
      );
      expect(LiveAppService.siteThemeFrom({'renkler': <String, dynamic>{}}), BrandColors.none, reason: 'CSS değişkeni yok');
      expect(LiveAppService.siteThemeFrom({'cssDegiskenleri': {'--c-primary': 'url(x)'}}), BrandColors.none);
    });
  });
}
