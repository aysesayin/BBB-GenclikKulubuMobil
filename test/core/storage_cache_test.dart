import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockStorage extends Mock implements FlutterSecureStorage {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('API önbelleği sınırı (CacheStore)', () {
    Future<CacheStore> store([Map<String, Object> prefs = const {}]) async {
      SharedPreferences.setMockInitialValues(Map.of(prefs));
      return CacheStore.create();
    }

    test('kayıt sayısı aşılınca en uzun süredir kullanılmayan silinir; okunan kayıt korunur', () async {
      final cache = await store();
      for (var i = 0; i < CacheStore.maxApiEntries; i++) {
        await cache.writeApi('api.k$i', '$i');
      }
      expect(cache.readApi('api.k0'), '0'); // okundu → en yeni sayılır
      await cache.writeApi('api.yeni', 'y');
      expect(cache.readApi('api.k0'), '0');
      expect(cache.readApi('api.k1'), isNull, reason: 'en eski kullanılan');
      expect(cache.readApi('api.yeni'), 'y');
    });

    test('önceki açılıştan kalan kayıtlar bu açılışta kullanılanlardan önce gider', () async {
      final cache = await store({for (var i = 0; i < CacheStore.maxApiEntries; i++) 'api.eski$i': 'e'});
      await cache.writeApi('api.bugun', 'b');
      await cache.writeApi('api.bugun2', 'b');
      expect(cache.readApi('api.bugun'), 'b');
      expect(cache.readApi('api.bugun2'), 'b');
      expect([for (var i = 0; i < CacheStore.maxApiEntries; i++) cache.readApi('api.eski$i')].whereType<String>(), hasLength(CacheStore.maxApiEntries - 2));
    });

    test('toplam boyut aşılınca eskiler silinir; tek başına büyük son kayıt kalır', () async {
      final cache = await store();
      final half = 'x' * (CacheStore.maxApiChars ~/ 2);
      // readString kullanım sırasını değiştirmez (readApi değiştirir).
      await cache.writeApi('api.a', half);
      await cache.writeApi('api.b', half);
      expect(cache.readString('api.a'), isNotNull);
      await cache.writeApi('api.c', 'kısa');
      expect(cache.readString('api.a'), isNull);
      expect(cache.readString('api.b'), isNotNull);
      await cache.writeApi('api.dev', 'x' * (CacheStore.maxApiChars + 1));
      expect(cache.readString('api.dev'), isNotNull);
      expect(cache.readString('api.b'), isNull);
      expect(cache.readString('api.c'), isNull);
    });

    test('tercihler ve user. kayıtları sınıra girmez, silinmez', () async {
      final cache = await store({'pref.locale': 'tr', 'user.session': '{}', 'pref.installed': true});
      for (var i = 0; i <= CacheStore.maxApiEntries; i++) {
        await cache.writeApi('api.k$i', '$i');
      }
      expect(cache.readString('pref.locale'), 'tr');
      expect(cache.readString('user.session'), '{}');
      expect(cache.readBool('pref.installed'), isTrue);
    });

    test('çıkışta (clearApiCache) temizlenir; sonra yazılan kayıtlar yeniden sayılır', () async {
      final cache = await store({'api.eski': 'e', 'user.session': '{}', 'pref.locale': 'tr'});
      await cache.writeApi('api.a', 'a');
      await cache.clearApiCache();
      expect(cache.readApi('api.a'), isNull);
      expect(cache.readApi('api.eski'), isNull);
      expect(cache.readString('user.session'), isNull);
      expect(cache.readString('pref.locale'), 'tr');
      await cache.writeApi('api.b', 'b');
      expect(cache.readApi('api.b'), 'b');
    });
  });

  group('güvenli depo bellek önbelleği (SecureStorage)', () {
    late _MockStorage storage;
    late SecureStorage secure;

    setUp(() {
      storage = _MockStorage();
      secure = SecureStorage(storage);
      when(() => storage.write(key: any(named: 'key'), value: any(named: 'value'))).thenAnswer((_) async {});
      when(() => storage.delete(key: any(named: 'key'))).thenAnswer((_) async {});
      when(() => storage.deleteAll()).thenAnswer((_) async {});
    });

    test('cihaz kimliği ve jeton bitişi her istekte depodan okunmaz (yokken de)', () async {
      when(() => storage.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      for (var i = 0; i < 5; i++) {
        expect(await secure.deviceId, isNull);
        expect(await secure.accessExpiry, isNull);
      }
      verify(() => storage.read(key: 'device.id')).called(1);
      verify(() => storage.read(key: 'auth.accessExpiry')).called(1);
    });

    test('misafirde (jeton yok) erişim jetonu her istekte depodan okunmaz; girişte kaydedilen hemen görülür', () async {
      when(() => storage.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      for (var i = 0; i < 5; i++) {
        expect(await secure.accessToken, isNull);
      }
      verify(() => storage.read(key: 'auth.accessToken')).called(1);
      await secure.saveTokens(access: 'a', refresh: 'r');
      expect(await secure.accessToken, 'a');
      verifyNever(() => storage.read(key: 'auth.accessToken'));
    });

    test('yenilemede yazılan bitiş hemen görülür; çıkışta unutulur', () async {
      when(() => storage.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      expect(await secure.accessExpiry, isNull);
      final exp = DateTime.utc(2099);
      await secure.saveTokens(access: 'a', refresh: 'r', accessExpiry: exp);
      expect(await secure.accessExpiry, exp);
      verify(() => storage.read(key: 'auth.accessExpiry')).called(1);
      await secure.clearTokens();
      expect(await secure.accessExpiry, isNull);
      expect(await secure.accessToken, isNull);
      verify(() => storage.read(key: 'auth.accessExpiry')).called(1);
    });

    test('çıkış sırasında süren okuma eski jetonu önbelleğe geri yazmaz', () async {
      final pending = Completer<String?>();
      when(() => storage.read(key: 'auth.accessToken')).thenAnswer((_) => pending.future);
      final read = secure.accessToken;
      await secure.clearTokens();
      pending.complete('eski');
      expect(await read, isNull);
      when(() => storage.read(key: 'auth.accessToken')).thenAnswer((_) async => null);
      expect(await secure.accessToken, isNull);
    });

    test('kaydedilen cihaz kimliği okunur; depo temizlenince yeniden okunur', () async {
      when(() => storage.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      await secure.saveDeviceId('d1');
      expect(await secure.deviceId, 'd1');
      verifyNever(() => storage.read(key: 'device.id'));
      await secure.wipe();
      expect(await secure.deviceId, isNull);
      verify(() => storage.read(key: 'device.id')).called(1);
    });
  });
}
