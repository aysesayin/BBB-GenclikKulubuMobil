import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/brand_colors.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_color_controller.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tema rengi: kişinin seçimi önceliklidir, "Otomatik" sitenin (panelin) rengine uyar; ikisi de cihazda kalır.
void main() {
  const navy = Color(0xFF1E3A8A);
  const forest = Color(0xFF14532D);
  final panel = BrandColors(primary: navy, secondary: forest);

  late CacheStore cache;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
  });

  test('ilk açılış: Otomatik, site teması yok → tasarımdaki palet', () {
    final c = ThemeColorController(cache);
    expect(c.choice, isNull);
    expect(c.colors, BrandColors.none);
    expect(identical(c.light, AppTheme.light), isTrue);
    expect(identical(c.dark, AppTheme.dark), isTrue);
  });

  test('site teması okunur, uygulanır ve bir sonraki açılışta hemen gelir', () async {
    final c = ThemeColorController(cache, fetchSite: () async => panel);
    var notified = 0;
    c.addListener(() => notified++);
    await c.refreshSite();
    expect(c.colors, panel);
    expect(c.light.extension<AppPalette>()!.teal, navy);
    expect(notified, 1);

    await c.refreshSite();
    expect(notified, 1, reason: 'aynı renk: yeniden çizim yok');

    final next = ThemeColorController(cache);
    expect(next.site, panel, reason: 'ağ beklemeden son bilinen renk');
  });

  test('okunamazsa son bilinen renk kalır; panel varsayılana dönerse uygulama da döner', () async {
    BrandColors? answer = panel;
    final c = ThemeColorController(cache, fetchSite: () async => answer);
    await c.refreshSite();
    answer = null;
    await c.refreshSite();
    expect(c.site, panel);

    answer = BrandColors.none;
    await c.refreshSite();
    expect(c.colors, BrandColors.none);
    expect(ThemeColorController(cache).site, BrandColors.none);
  });

  test('kişinin seçimi panelin ana renginin önüne geçer; ikincil panelden kalır; Otomatik panele döner', () async {
    final c = ThemeColorController(cache, fetchSite: () async => panel);
    await c.refreshSite();
    var notified = 0;
    c.addListener(() => notified++);

    await c.setChoice(ThemeColorChoice.orange);
    expect(c.colors.primary, ThemeColorChoice.orange.color);
    expect(c.colors.secondary, forest);
    expect(c.light.extension<AppPalette>()!.primary, ThemeColorChoice.orange.color);
    expect(notified, 1);
    await c.setChoice(ThemeColorChoice.orange);
    expect(notified, 1);

    expect(ThemeColorController(cache).choice, ThemeColorChoice.orange, reason: 'seçim cihazda saklanır');

    await c.setChoice(null);
    expect(c.colors, panel);
    expect(ThemeColorController(cache).choice, isNull);
  });

  test('Turkuaz seçimi tasarımdaki elle ayarlı paleti verir (panel başka renk olsa da)', () async {
    final c = ThemeColorController(cache, fetchSite: () async => BrandColors(primary: navy));
    await c.refreshSite();
    await c.setChoice(ThemeColorChoice.turquoise);
    expect(c.colors, BrandColors.none);
    expect(identical(c.light, AppTheme.light), isTrue);
  });

  test('bilinmeyen kayıtlı seçim Otomatik sayılır; bozuk site kaydı yok sayılır', () async {
    SharedPreferences.setMockInitialValues({'pref.themeColor': 'gökkuşağı', 'pref.siteThemeColors': '[1,2]'});
    final c = ThemeColorController(await CacheStore.create());
    expect(c.choice, isNull);
    expect(c.site, BrandColors.none);
  });
}
