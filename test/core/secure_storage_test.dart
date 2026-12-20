import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockStorage extends Mock implements FlutterSecureStorage {}

const _user = '{"id":"v1","firstName":"Ayşe","lastName":"Su"}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(SessionController, SecureStorage, CacheStore)> start({
    Map<String, String> secure = const {},
    Map<String, Object> prefs = const {},
  }) async {
    FlutterSecureStorage.setMockInitialValues(Map.of(secure));
    SharedPreferences.setMockInitialValues(Map.of(prefs));
    final storage = SecureStorage();
    final cache = await CacheStore.create();
    return (SessionController(secure: storage, cache: cache), storage, cache);
  }

  group('yeniden kurulum (iOS anahtar zinciri uygulama silinince kalır)', () {
    test('yerel ayarlar boş, eski jetonlar var → depo temizlenir, misafir açılır, işaret yazılır', () async {
      final (session, secure, cache) = await start(secure: {'auth.accessToken': 'eski', 'auth.refreshToken': 'r', 'card.lastPin': '1234'});
      await session.restore();
      expect(session.status, SessionStatus.guest);
      expect(await secure.accessToken, isNull);
      expect(await secure.refreshToken, isNull);
      expect(await secure.lastCardPin, isNull);
      expect(cache.readBool('pref.installed'), isTrue);
    });

    test('girişli kurulum (oturum kaydı var) → jetonlara dokunulmaz, sonraki açılışta da', () async {
      final (session, secure, _) = await start(
        secure: {'auth.accessToken': 'a', 'auth.refreshToken': 'r'},
        prefs: {'user.session': _user},
      );
      await session.restore();
      expect(session.status, SessionStatus.authenticated);
      await session.restore();
      expect(session.status, SessionStatus.authenticated);
      expect(await secure.refreshToken, 'r');
    });

    test('bu işaretten önce kurulmuş uygulama (onboarding görülmüş) → jetonlar korunur', () async {
      final (session, secure, _) = await start(secure: {'auth.refreshToken': 'r'}, prefs: {'pref.onboardingSeen': true});
      await session.restore();
      expect(await secure.refreshToken, 'r');
    });

    test('temizlikten sonra açılan oturum bir sonraki açılışta silinmez', () async {
      final (session, secure, _) = await start();
      await session.restore();
      await session.signIn(accessToken: 'a1', refreshToken: 'r1', user: const SessionUser(id: 'v1', firstName: 'Ayşe', lastName: 'Su'));
      await session.restore();
      expect(session.status, SessionStatus.authenticated);
      expect(await secure.refreshToken, 'r1');
    });

    test('bozuk oturum kaydı → misafir açılır ve kayıt silinir', () async {
      final (session, _, cache) = await start(secure: {'auth.accessToken': 'a'}, prefs: {'user.session': '{"ad":"eski biçim"}'});
      await session.restore();
      expect(session.status, SessionStatus.guest);
      expect(cache.readJson('user.session'), isNull);
    });
  });

  group('depo hatası uygulamayı düşürmez', () {
    late _MockStorage storage;
    late List<Object> errors;
    late SecureStorage secure;

    setUp(() {
      storage = _MockStorage();
      errors = [];
      secure = SecureStorage(storage)..onError = (e, _) => errors.add(e);
      when(() => storage.deleteAll()).thenAnswer((_) async {});
      when(() => storage.delete(key: any(named: 'key'))).thenAnswer((_) async {});
    });

    test('okuma hatası → kayıt yok sayılır, bildirilir; açılış misafirle sürer', () async {
      when(() => storage.read(key: any(named: 'key'))).thenThrow(PlatformException(code: 'Unexpected', message: 'Failed to unwrap key'));
      SharedPreferences.setMockInitialValues({'user.session': _user, 'pref.installed': true});
      final session = SessionController(secure: secure, cache: await CacheStore.create());
      await session.restore();
      expect(session.status, SessionStatus.guest);
      expect(await secure.refreshToken, isNull);
      expect(errors, isNotEmpty);
    });

    test('yazma hatası → depo temizlenip bir kez daha denenir', () async {
      var failures = 1;
      when(() => storage.write(key: any(named: 'key'), value: any(named: 'value'))).thenAnswer((_) async {
        if (failures-- > 0) throw PlatformException(code: 'Unexpected');
      });
      await secure.saveTokens(access: 'a', refresh: 'r');
      verify(() => storage.deleteAll()).called(1);
      verify(() => storage.write(key: 'auth.accessToken', value: 'a')).called(2);
      verify(() => storage.write(key: 'auth.refreshToken', value: 'r')).called(1);
      expect(await secure.accessToken, 'a');
    });

    test('ikinci yazma da başarısız → hata çağırana gider, bellekte jeton kalmaz', () async {
      when(() => storage.write(key: any(named: 'key'), value: any(named: 'value'))).thenThrow(PlatformException(code: 'Unexpected'));
      when(() => storage.read(key: any(named: 'key'))).thenAnswer((_) async => null);
      await expectLater(secure.saveTokens(access: 'a', refresh: 'r'), throwsA(isA<PlatformException>()));
      expect(await secure.accessToken, isNull);
    });

    test('çıkışta kayıt silinemezse depo tümüyle temizlenir; önbellek kayıtları sessizce geçilir', () async {
      when(() => storage.delete(key: any(named: 'key'))).thenThrow(PlatformException(code: 'Unexpected'));
      when(() => storage.write(key: any(named: 'key'), value: any(named: 'value'))).thenThrow(PlatformException(code: 'Unexpected'));
      await secure.clearTokens();
      verify(() => storage.deleteAll()).called(1);
      await secure.saveCardPin('1234');
      await secure.saveDeviceId('d1');
      expect(errors, hasLength(3));
    });
  });

  test('açılışta main ve splash aynı anda geri yüklerse depo bir kez okunur, dinleyene bir kez haber gider', () async {
    final storage = _MockStorage();
    final token = Completer<String?>();
    when(() => storage.read(key: any(named: 'key'))).thenAnswer((_) => token.future);
    SharedPreferences.setMockInitialValues({'user.session': _user, 'pref.installed': true});
    final session = SessionController(secure: SecureStorage(storage), cache: await CacheStore.create());
    var notified = 0;
    session.addListener(() => notified++);

    final fromMain = session.restore();
    final fromSplash = session.restore();
    token.complete('a');
    await Future.wait([fromMain, fromSplash]);

    expect(session.status, SessionStatus.authenticated);
    verify(() => storage.read(key: 'auth.accessToken')).called(1);
    expect(notified, 1);
  });

  group('signOutEverywhere (kişinin istediği çıkış)', () {
    test('önce sunucu çıkışı (jetonlar hâlâ depoda), sonra yerel temizlik', () async {
      final (session, secure, _) = await start(secure: {'auth.accessToken': 'a', 'auth.refreshToken': 'r'}, prefs: {'user.session': _user});
      await session.restore();
      String? refreshSeen;
      session.setRemoteSignOut(() async => refreshSeen = await secure.refreshToken);
      await session.signOutEverywhere();
      expect(refreshSeen, 'r');
      expect(await secure.refreshToken, isNull);
      expect(session.status, SessionStatus.guest);
    });

    test('sunucu çıkışı hata verse de yerel oturum kapanır', () async {
      final (session, secure, _) = await start(secure: {'auth.accessToken': 'a', 'auth.refreshToken': 'r'}, prefs: {'user.session': _user});
      await session.restore();
      session.setRemoteSignOut(() async => throw StateError('ağ'));
      await session.signOutEverywhere();
      expect(await secure.accessToken, isNull);
      expect(session.isGuest, isTrue);
    });

    test('signOut (yenileme reddi) sunucu çıkışını çağırmaz', () async {
      final (session, _, _) = await start(secure: {'auth.accessToken': 'a', 'auth.refreshToken': 'r'}, prefs: {'user.session': _user});
      var remote = 0;
      session.setRemoteSignOut(() async => remote++);
      await session.signOut();
      expect(remote, 0);
    });
  });

  test('iOS erişim düzeyi: ilk kilit açılışından sonra, yalnız bu cihaz', () {
    expect(SecureStorage.iosOptions.accessibility, KeychainAccessibility.first_unlock_this_device);
  });
}
