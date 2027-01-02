import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/theme/theme_strip.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/effect/particle_field.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/theme_strip_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strip_fixtures.dart';

void main() {
  late CacheStore cache;
  late DateTime now;
  late ApiResult<ThemeStrip?> answer;
  late int reads;
  final a = ThemeStrip.parse(themeJson(title: 'a', end: '2027-01-02T12:00:00Z'))!;
  final b = ThemeStrip.parse(themeJson(title: 'b', end: '2027-01-05T12:00:00Z', id: 'z2'))!;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    now = DateTime.utc(2027, 1, 2, 10);
    answer = Success(a);
    reads = 0;
  });

  ThemeStripController make() {
    final c = ThemeStripController(
      cache,
      now: () => now,
      fetch: () async {
        reads++;
        return answer;
      },
    );
    addTearDown(c.dispose);
    return c;
  }

  test('okunan tema saklanır, sonraki açılışta hemen gelir; süresi geçtiyse gelmez', () async {
    final c = make();
    expect(c.strip, isNull);
    await c.refresh();
    expect(c.strip, a);
    expect(make().strip, a);
    now = DateTime.utc(2027, 1, 2, 12);
    expect(make().strip, isNull);
  });

  test('istek hatası sessiz: eldeki tema kalır; tema kalkınca şerit ve saklanan kopya gider', () async {
    final c = make();
    await c.refresh();
    answer = const Failure(NetworkException());
    await c.refresh();
    expect(c.strip, a);
    answer = const Success(null);
    await c.refresh();
    expect(c.strip, isNull);
    expect(make().strip, isNull);
  });

  test('bitişi okunamayan tema çizilir ama saklanmaz', () async {
    answer = Success(ThemeStrip.parse(themeJson(end: 'bozuk')));
    final c = make();
    await c.refresh();
    expect(c.strip, isNotNull);
    expect(make().strip, isNull);
  });

  test('ana sayfa ekrandayken ilk kez gelen tema bekler; sayfa görünmez olunca ya da yenilenince çizilir', () async {
    final page = Object(), next = Object();
    final c = make()..enter(page);
    await c.refresh();
    expect(c.strip, isNull);
    // Sayfa yeniden kuruldu: eskinin ayrılışı yeni sayfayı etkilemez.
    c
      ..enter(next)
      ..leave(page);
    expect(c.strip, isNull);
    c.leave(next);
    expect(c.strip, a);

    // Şerit zaten varken değişim hemen uygulanır.
    c.enter(next);
    answer = Success(b);
    await c.refresh();
    expect(c.strip, b);

    await cache.remove(ThemeStripController.cacheKey);
    final d = make()..enter(page);
    await d.refresh(reveal: true);
    expect(d.strip, b);
  });

  test('efekt: yalnız bilinen kod; kapatma aynı zamanlamada sürer, yenisinde açılır', () async {
    ThemeStrip s(String? effect, {String id = 'z1', bool plain = false}) =>
        ThemeStrip.parse(themeJson(effect: effect, id: id, plain: plain, end: '2027-01-05T12:00:00Z'))!;
    Future<ThemeEffect?> read(ThemeStripController c, ThemeStrip strip) async {
      answer = Success(strip);
      await c.refresh();
      return c.effect;
    }

    final c = make();
    expect(c.effect, isNull);
    expect(await read(c, s('kar')), ThemeEffect.snow);
    expect(await read(c, s('konfeti')), ThemeEffect.confetti);
    expect(await read(c, s('duman')), isNull);
    expect(await read(c, s(null)), isNull);
    expect(await read(c, s('kar', plain: true)), isNull);
    await read(c, s('kar'));
    await c.turnOffEffect();
    expect(c.effect, isNull);
    expect(make().effect, isNull, reason: 'sonraki açılış');
    expect(await read(c, s('kar', id: 'z2')), ThemeEffect.snow);
    // Kimliksiz tema: kapatma saklanmaz, bu açılışta geçerlidir.
    await read(c, s('kar', id: ''));
    await c.turnOffEffect();
    expect(c.effect, isNull);
    expect(make().effect, ThemeEffect.snow);
  });

  testWidgets('bitiş anında kalkar ve yeniden okunur; öne gelişte de okunur', (t) async {
    final c = make()..start();
    await t.pump();
    expect((c.strip, reads), (a, 1));
    answer = Success(b);
    now = DateTime.utc(2027, 1, 2, 12);
    await t.pump(const Duration(hours: 2));
    expect((c.strip, reads), (b, 2));
    // Uzun süreli temada zamanlayıcı ara verir, erken kaldırmaz.
    now = now.add(const Duration(hours: 12));
    await t.pump(const Duration(hours: 12));
    expect((c.strip, reads), (b, 2));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(reads, 3);
    answer = const Failure(NetworkException());
    now = DateTime.utc(2027, 1, 6);
    await t.pump(const Duration(hours: 12));
    expect(c.strip, isNull, reason: 'istek düşse de süresi geçen tema çizilmez');
  });
}
