import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('varsayılan Türkçe; seçim saklanır, çıkışta (api/user önbelleği temizlenince) kalır', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final c = LocaleController(cache);
    expect(c.code, 'tr');
    var notified = 0;
    c.addListener(() => notified++);
    await c.setCode('en');
    expect(c.locale, const Locale('en'));
    expect(notified, 1);
    await c.setCode('en');
    expect(notified, 1);

    await cache.clearApiCache();
    expect(LocaleController(cache).code, 'en');
  });

  test('desteklenmeyen kod Türkçeye döner', () async {
    SharedPreferences.setMockInitialValues({'pref.locale': 'fr'});
    expect(LocaleController(await CacheStore.create()).code, 'tr');
    expect(LocaleController.normalize(null), 'tr');
    expect(LocaleController.normalize('de'), 'de');
  });
}
