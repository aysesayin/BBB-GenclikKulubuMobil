import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/auth_session.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_link.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_link_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/child_link_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Service extends Mock implements ChildLinkService {}

const _childTokens = ChildSessionTokens(accessToken: 'a-cocuk', refreshToken: 'r-cocuk', sessionId: 'o-cocuk');
const _childUser = AuthUser(id: 'cocuk-1', firstName: 'Deniz', lastName: 'S');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Service service;
  late SecureStorage secure;
  late CacheStore cache;
  late SessionController session;
  late List<String> steps;
  late ChildLinkRepositoryImpl repo;
  String? pushRefresh, refreshAtPush;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    service = _Service();
    secure = SecureStorage();
    cache = await CacheStore.create();
    session = SessionController(secure: secure, cache: cache);
    await session.restore();
    steps = [];
    pushRefresh = null;
    refreshAtPush = null;
    session.addBeforeSignOut(() async => steps.add('beforeSignOut'));
    repo = ChildLinkRepositoryImpl(
      service,
      secure: secure,
      session: session,
      refreshAccess: () async => steps.add('access'),
      reRegisterPush: ({refreshToken}) async {
        steps.add('push');
        pushRefresh = refreshToken;
        refreshAtPush = await secure.refreshToken;
      },
      clearBrowserSession: () async => steps.add('browser'),
      deviceName: 'Redmi Note 13',
      deviceType: 'ANDROID',
    );
    when(() => service.currentUser()).thenAnswer((_) async => const Success(_childUser));
  });

  group('linkThisDevice (çocuğun cihazı)', () {
    test('misafir: bagla → jetonlar, kullanıcı, oturum, erişim; cihaz modeli gider', () async {
      when(
        () => service.link(code: any(named: 'code'), linkId: any(named: 'linkId'), deviceType: any(named: 'deviceType'), deviceName: any(named: 'deviceName')),
      ).thenAnswer((_) async => const Success(_childTokens));
      final r = await repo.linkThisDevice(code: '482913', linkId: 'l-1');
      expect(r, isA<Success<void>>());
      verify(() => service.link(code: '482913', linkId: 'l-1', deviceType: 'ANDROID', deviceName: 'Redmi Note 13')).called(1);
      expect(await secure.accessToken, 'a-cocuk');
      expect(await secure.refreshToken, 'r-cocuk');
      expect(session.isAuthenticated, isTrue);
      expect(session.user?.id, 'cocuk-1');
      expect(steps, ['access'], reason: 'push girişteki gibi oturum dinleyicisinden; yeniden kayıt çağrılmaz');
      expect(cache.readBool('pref.onboardingSeen'), isTrue);
    });

    test('oturum açıkken istek atılmaz: 409 oturum_acik', () async {
      await session.signIn(accessToken: 'a-veli', refreshToken: 'r-veli', user: const SessionUser(id: 'veli', firstName: 'A', lastName: 'B'));
      final r = await repo.linkThisDevice(code: '482913');
      expect((r as Failure).error.code, ChildProfileCodes.sessionOpen);
      verifyNever(
        () => service.link(code: any(named: 'code'), linkId: any(named: 'linkId'), deviceType: any(named: 'deviceType'), deviceName: any(named: 'deviceName')),
      );
    });

    test('hata olduğu gibi döner, oturum açılmaz', () async {
      when(
        () => service.link(code: any(named: 'code'), linkId: any(named: 'linkId'), deviceType: any(named: 'deviceType'), deviceName: any(named: 'deviceName')),
      ).thenAnswer((_) async => const Failure(ValidationException(code: ChildProfileCodes.codeInvalid)));
      final r = await repo.linkThisDevice(code: '000000');
      expect((r as Failure).error.code, ChildProfileCodes.codeInvalid);
      expect(session.isGuest, isTrue);
      expect(await secure.accessToken, isNull);
    });

    test('cihazAdi 100 karakteri aşmaz; varsayılan genel ad', () {
      final long = ChildLinkRepositoryImpl(
        service,
        secure: secure,
        session: session,
          refreshAccess: () async {},
        reRegisterPush: ({refreshToken}) async {},
        deviceName: 'x' * 150,
      );
      expect(long.deviceName.length, 100);
      final plain = ChildLinkRepositoryImpl(
        service,
        secure: secure,
        session: session,
          refreshAccess: () async {},
        reRegisterPush: ({refreshToken}) async {},
      );
      expect(plain.deviceName, anyOf('Android cihaz', 'iOS cihaz'));
    });

    test('cihaz modeli platformdan okunur; okunamazsa genel ad', () async {
      ChildLinkRepositoryImpl withModel(Future<String> Function() model) => ChildLinkRepositoryImpl(
        service,
        secure: secure,
        session: session,
        refreshAccess: () async {},
        reRegisterPush: ({refreshToken}) async {},
        modelName: model,
        deviceType: 'ANDROID',
      );
      when(
        () => service.link(code: any(named: 'code'), linkId: any(named: 'linkId'), deviceType: any(named: 'deviceType'), deviceName: any(named: 'deviceName')),
      ).thenAnswer((_) async => const Failure(ValidationException(code: ChildProfileCodes.codeInvalid)));
      await withModel(() async => 'Google Pixel 7').linkThisDevice(code: '482913');
      verify(() => service.link(code: '482913', linkId: null, deviceType: 'ANDROID', deviceName: 'Google Pixel 7')).called(1);
      await withModel(() async => throw StateError('kanal yok')).linkThisDevice(code: '482913');
      verify(() => service.link(code: '482913', linkId: null, deviceType: 'ANDROID', deviceName: any(named: 'deviceName', that: endsWith('cihaz')))).called(1);
      await withModel(() async => 'M' * 140).linkThisDevice(code: '482913');
      verify(() => service.link(code: '482913', linkId: null, deviceType: 'ANDROID', deviceName: 'M' * 100)).called(1);
    });
  });

  group('assignThisDevice (veli: bu cihazı çocuğa ata)', () {
    setUp(() async {
      await session.signIn(accessToken: 'a-veli', refreshToken: 'r-veli', user: const SessionUser(id: 'veli', firstName: 'A', lastName: 'B'));
      await cache.writeJson('user.child_access', {'owner': 'veli', 'access': <String, Object?>{}});
      await cache.writeJson('user.ozel', {'x': 1});
      await cache.writeBool('pref.onboardingSeen', value: true);
    });

    test('jetonlar değişir, velinin önbelleği silinir, push çocuk jetonuyla yeniden kaydedilir, sunucu çıkışı yok', () async {
      when(
        () => service.assign(childId: any(named: 'childId'), refreshToken: any(named: 'refreshToken'), consentTextId: any(named: 'consentTextId')),
      ).thenAnswer((_) async => const Success(_childTokens));
      final r = await repo.assignThisDevice(childId: 'c-1', consentTextId: 'm-1');
      expect(r, isA<Success<void>>());
      verify(() => service.assign(childId: 'c-1', refreshToken: 'r-veli', consentTextId: 'm-1')).called(1);
      expect(await secure.accessToken, 'a-cocuk');
      expect(await secure.refreshToken, 'r-cocuk');
      expect(await secure.sessionId, 'o-cocuk');
      // Kişiye bağlı önbellek silindi, tercihler kaldı.
      expect(cache.readJson('user.child_access'), isNull);
      expect(cache.readJson('user.ozel'), isNull);
      expect(cache.readBool('pref.onboardingSeen'), isTrue);
      // Push: yeni oturumun refresh token'ıyla, jetonlar değiştikten sonra.
      expect(pushRefresh, 'r-cocuk');
      expect(refreshAtPush, 'r-cocuk');
      expect(steps, ['browser', 'push', 'access'], reason: 'çıkış kancaları (push silme, sunucu çıkışı) çalışmaz');
      expect(session.user?.id, 'cocuk-1');
      expect(cache.readJson('user.session')?['id'], 'cocuk-1');
    });

    test('veli_oturumu_gecersiz: jetonlar ve önbellek olduğu gibi', () async {
      when(
        () => service.assign(childId: any(named: 'childId'), refreshToken: any(named: 'refreshToken'), consentTextId: any(named: 'consentTextId')),
      ).thenAnswer((_) async => const Failure(ValidationException(code: ChildProfileCodes.parentSessionInvalid)));
      final r = await repo.assignThisDevice(childId: 'c-1', consentTextId: 'm-1');
      expect((r as Failure).error.code, ChildProfileCodes.parentSessionInvalid);
      expect(await secure.refreshToken, 'r-veli');
      expect(cache.readJson('user.ozel'), isNotNull);
      expect(steps, isEmpty);
      expect(session.user?.id, 'veli');
    });

    test('refresh token yoksa istek atılmaz', () async {
      await secure.clearTokens();
      final r = await repo.assignThisDevice(childId: 'c-1', consentTextId: 'm-1');
      expect((r as Failure).error, isA<UnauthorizedException>());
    });
  });

  test('özellik kapalı: 404 ya da aydinlatma_yok', () {
    expect(isChildLinkFeatureOff(const NotFoundException(code: ChildProfileCodes.disclosureMissing)), isTrue);
    expect(isChildLinkFeatureOff(const ValidationException(code: ChildProfileCodes.disclosureMissing)), isTrue);
    expect(isChildLinkFeatureOff(const NetworkException()), isFalse);
  });
}
