import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/storage/api_file_cache.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('api_cache_test'));
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  ApiFileCache cache({int maxEntries = 100, int maxChars = 1000000}) =>
      ApiFileCache(dir, maxEntries: maxEntries, maxChars: maxChars);

  group('API yanıt dosya deposu (ApiFileCache)', () {
    test('yazılan metin ve JSON okunur; büyük liste ayrı isolate yolundan da aynı çıkar', () async {
      final c = cache();
      await c.ready;
      await c.writeText('api.a', '{"x":1}');
      final big = [for (var i = 0; i < ApiFileCache.isolateItems + 5; i++) {'id': i, 'ad': 'Şehir $i'}];
      await c.writeData('api.liste', {'kayitlar': big});
      await c.writeData('api.kucuk', [1, 2]);
      expect(c.readSync('api.a'), '{"x":1}');
      expect(jsonDecode((await c.read('api.liste'))!), {'kayitlar': big});
      expect(c.readSync('api.kucuk'), '[1,2]');
      expect(c.readSync('api.yok'), isNull);
    });

    test('yeni açılışta (yeni nesne) kayıtlar diskten okunur', () async {
      final c = cache();
      await c.writeText('api.kalici', 'k');
      final again = cache();
      await again.ready;
      expect(again.readSync('api.kalici'), 'k');
    });

    test('aynı kayda üst üste yazılırsa en son başlayan yazma kalır', () async {
      final c = cache();
      await c.ready;
      final big = [for (var i = 0; i < 200; i++) 'eski $i'];
      final slow = c.writeData('api.k', big); // isolate'te, yavaş
      final fast = c.writeText('api.k', 'yeni');
      await Future.wait([slow, fast]);
      expect(c.readSync('api.k'), 'yeni');
      expect(dir.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty, reason: 'yarım dosya kalmaz');
    });

    test('temizlikten önce başlayan yazma temizlikten sonra kayıt bırakmaz', () async {
      final c = cache();
      await c.ready;
      await c.writeText('api.eski', 'e');
      final pending = c.writeData('api.geciken', [for (var i = 0; i < 200; i++) i]);
      await c.clear();
      await pending;
      expect(c.readSync('api.eski'), isNull);
      expect(c.readSync('api.geciken'), isNull);
      await c.writeText('api.sonra', 's');
      expect(c.readSync('api.sonra'), 's');
    });

    test('kayıt sayısı aşılınca en uzun süredir kullanılmayan silinir; okunan korunur', () async {
      final c = cache(maxEntries: 3);
      await c.ready;
      await c.writeText('api.1', '1');
      await c.writeText('api.2', '2');
      await c.writeText('api.3', '3');
      expect(c.readSync('api.1'), '1'); // en yeni kullanılan
      await c.writeText('api.4', '4');
      expect(c.readSync('api.2'), isNull);
      expect(c.readSync('api.1'), '1');
      expect(c.readSync('api.3'), '3');
      expect(c.readSync('api.4'), '4');
    });

    test('toplam boyut aşılınca eskiler gider; tek başına büyük son kayıt kalır', () async {
      final c = cache(maxChars: 100);
      await c.ready;
      await c.writeText('api.a', 'x' * 40);
      await c.writeText('api.b', 'x' * 40);
      await c.writeText('api.c', 'x' * 200);
      expect(c.readSync('api.a'), isNull);
      expect(c.readSync('api.b'), isNull);
      expect(c.readSync('api.c'), hasLength(200));
    });

    test('özet çakışmasında başka anahtarın kaydı okunmaz', () async {
      final c = cache();
      await c.ready;
      File('${dir.path}${Platform.pathSeparator}${ApiFileCache.nameOf('api.a')}').writeAsStringSync('api.b\nbaşka');
      expect(c.readSync('api.a'), isNull);
    });

    test('silinen kayıt okunmaz; süren yazması da geri getirmez', () async {
      final c = cache();
      await c.ready;
      await c.writeText('api.s', 'v');
      final pending = c.writeData('api.s', [for (var i = 0; i < 200; i++) i]);
      await c.remove('api.s');
      await pending;
      expect(c.readSync('api.s'), isNull);
    });
  });

  group('CacheStore dosya deposuyla', () {
    test('API kayıtları dosyada; tercihler SharedPreferences\'ta kalır; çıkışta API temizlenir', () async {
      SharedPreferences.setMockInitialValues({'pref.locale': 'tr', 'user.session': '{}'});
      final prefs = await SharedPreferences.getInstance();
      final store = CacheStore(prefs, apiDir: dir);
      await store.putApi('api.ev', {'a': 1});
      expect(store.readApi('api.ev'), '{"a":1}');
      expect(prefs.containsKey('api.ev'), isFalse);
      await store.writeApi('api.metin', 'm');
      expect(await store.readApiAsync('api.metin'), 'm');
      await store.remove('api.metin');
      expect(store.readApi('api.metin'), isNull);
      await store.clearApiCache();
      expect(store.readApi('api.ev'), isNull);
      expect(store.readString('user.session'), isNull);
      expect(store.readString('pref.locale'), 'tr');
    });

    test('taşınmamış eski kayıt SharedPreferences\'tan okunur', () async {
      SharedPreferences.setMockInitialValues({'api.eski': 'e'});
      final store = CacheStore(await SharedPreferences.getInstance(), apiDir: dir);
      expect(store.readApi('api.eski'), 'e');
      expect(await store.readApiAsync('api.eski'), 'e');
    });

    test('eski kayıtlar dosyalara taşınır ve SharedPreferences\'tan silinir; bu açılışta yazılan kayıt ezilmez', () async {
      SharedPreferences.setMockInitialValues({'api.a': 'eski a', 'api.b': 'eski b', 'pref.locale': 'tr'});
      final prefs = await SharedPreferences.getInstance();
      final store = CacheStore(prefs, apiDir: dir);
      await store.writeApi('api.b', 'yeni b');
      await store.moveApiFromPrefs();
      expect(prefs.getKeys(), {'pref.locale'});
      expect(store.readApi('api.a'), 'eski a');
      expect(store.readApi('api.b'), 'yeni b');
    });

    test('yazılamayan önbellek hata fırlatmaz', () async {
      SharedPreferences.setMockInitialValues({});
      // Klasör yerine dosya: ne oluşturulabilir ne içine yazılabilir.
      final blocked = File('${dir.path}${Platform.pathSeparator}dosya')..writeAsStringSync('');
      final store = CacheStore(await SharedPreferences.getInstance(), apiDir: Directory(blocked.path));
      await expectLater(store.putApi('api.x', {'a': 1}), completes);
      expect(store.readApi('api.x'), isNull);
    });
  });
}
