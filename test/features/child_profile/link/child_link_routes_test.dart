import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/app_router.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/child_access_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Çocuk profili kur" misafire açık; velinin bağlama ekranı korumalı ve çocuk oturumunda kapalı.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SessionController session;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    session = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
    await session.restore();
  });

  test('adresler', () {
    expect(Routes.childDeviceLink('c 1'), '/profil/cocuk-bagla/c%201');
    expect(Routes.childDeviceLink('c1', assign: true), '/profil/cocuk-bagla/c1?mod=ata');
  });

  test('misafir: kurulum açık, bağlama ekranı karşılamaya', () {
    expect(guardRoute(session, Routes.childSetup), isNull);
    expect(guardRoute(session, Routes.childDeviceLink('c1')), startsWith(Routes.welcome));
  });

  test('çocuk oturumu: bağlama ekranı veliye ait', () async {
    const child = ChildAccess(isChild: true, permissions: {}, linkPath: ChildLinkPath.code, logoutApprovalRequired: true);
    final access = ChildAccessController(session: session, fetch: () async => const Success(child));
    addTearDown(access.dispose);
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'c', firstName: 'D', lastName: 'S'));
    access.start(listenLifecycle: false);
    await access.refresh();
    expect(guardRoute(session, Routes.childDeviceLink('c1'), childAccess: access), Routes.childBlocked);
    expect(guardRoute(session, Routes.childSetup, childAccess: access), isNull, reason: 'ekran kendisi "önce çıkış" der');
  });
}
