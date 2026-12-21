import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/child_access_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/session/child_access_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _child = ChildAccess(isChild: true, permissions: {ChildPermission.game}, linkPath: ChildLinkPath.code, logoutApprovalRequired: true);
const _user = SessionUser(id: 'v1', firstName: 'Elif', lastName: 'Y');

/// Çocuk profili erişimi: girişte/restore'da/ön plana dönüşte/403 `cocuk.izin_kapali`'de yenilenir; hata → yetişkin;
/// çıkışta silinir.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SessionController session;
  late List<Completer<ApiResult<ChildAccess>>> calls;
  late ChildAccessController controller;
  var now = DateTime(2026, 12, 21, 10);

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    session = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
    calls = [];
    now = DateTime(2026, 12, 21, 10);
    controller = ChildAccessController(
      session: session,
      fetch: () {
        final c = Completer<ApiResult<ChildAccess>>();
        calls.add(c);
        return c.future;
      },
      clock: () => now,
    )..start(listenLifecycle: false);
  });

  tearDown(() => controller.dispose());

  test('misafirde okunmaz, yetişkin', () async {
    await session.restore();
    await settle();
    expect(calls, isEmpty);
    expect(controller.access, ChildAccess.adult);
    await controller.refresh();
    expect(calls, isEmpty);
  });

  test('girişte okunur; çocuk erişimi yazılır ve dinleyenlere bildirilir', () async {
    var notified = 0;
    controller.addListener(() => notified++);
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    expect(calls, hasLength(1));
    calls.single.complete(const Success(_child));
    await settle();
    expect(controller.isChild, isTrue);
    expect(controller.allows(ChildPermission.game), isTrue);
    expect(controller.allows(ChildPermission.buan), isFalse);
    expect(controller.access.logoutApprovalRequired, isTrue);
    expect(notified, 1);
  });

  test('restore (açık oturum) okur', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    calls.single.complete(const Success(_child));
    await settle();
    // Yeni açılış: aynı depodan restore.
    final restored = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
    final again = <Completer<ApiResult<ChildAccess>>>[];
    final c2 = ChildAccessController(
      session: restored,
      fetch: () {
        final c = Completer<ApiResult<ChildAccess>>();
        again.add(c);
        return c.future;
      },
    )..start(listenLifecycle: false);
    addTearDown(c2.dispose);
    await restored.restore();
    expect(again, hasLength(1));
    again.single.complete(const Success(_child));
    await settle();
    expect(c2.isChild, isTrue);
  });

  test('geçici hata (ağ, 5xx, istisna) son bilinen erişimi korur; 404 (uç yok) → yetişkin', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    calls.last.complete(const Success(_child));
    await settle();
    expect(controller.isChild, isTrue);
    for (final error in const <AppException>[NetworkException(), ServerException(statusCode: 500), RateLimitException()]) {
      final pending = controller.refresh();
      calls.last.complete(Failure(error));
      await pending;
      expect(controller.access, _child, reason: '$error');
    }
    final thrown = controller.refresh();
    calls.last.completeError(StateError('beklenmedik'));
    await thrown;
    expect(controller.access, _child);

    final gone = controller.refresh();
    calls.last.complete(const Failure(NotFoundException()));
    await gone;
    expect(controller.access, ChildAccess.adult, reason: 'eski sunucu: uç yok');
  });

  test('hiç bilinen erişim yokken hata → yetişkin', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    calls.single.complete(const Failure(NetworkException()));
    await settle();
    expect(controller.access, ChildAccess.adult);
  });

  group('son bilinen erişim önbellekte (kişiye bağlı, user. öneki)', () {
    Future<(SessionController, ChildAccessController, List<Completer<ApiResult<ChildAccess>>>)> reopen() async {
      final cache = await CacheStore.create();
      final restored = SessionController(secure: SecureStorage(), cache: cache);
      final again = <Completer<ApiResult<ChildAccess>>>[];
      final c = ChildAccessController(
        session: restored,
        cache: cache,
        fetch: () {
          final f = Completer<ApiResult<ChildAccess>>();
          again.add(f);
          return f.future;
        },
      )..start(listenLifecycle: false);
      addTearDown(c.dispose);
      return (restored, c, again);
    }

    test('açılışta (restore) önbellekteki erişim hemen kullanılır, sonra yenilenir; ağ hatasında korunur', () async {
      final (first, c1, calls1) = await reopen();
      await first.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
      calls1.single.complete(const Success(_child));
      await settle();

      final (restored, c2, calls2) = await reopen();
      await restored.restore();
      expect(c2.access, _child, reason: 'yetişkin menüsü bir an bile çizilmez');
      expect(calls2, hasLength(1), reason: 'ardından sunucudan yenilenir');
      calls2.single.complete(const Failure(NetworkException()));
      await settle();
      expect(c2.access, _child);
    });

    test('başka hesabın önbelleği kullanılmaz; çıkışta silinir', () async {
      final (first, c1, calls1) = await reopen();
      await first.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
      calls1.single.complete(const Success(_child));
      await settle();
      await first.signIn(accessToken: 'b', refreshToken: 'r2', user: const SessionUser(id: 'v2', firstName: 'Ali', lastName: 'K'));
      expect(c1.access, ChildAccess.adult);
      calls1.last.complete(const Failure(NetworkException()));
      await settle();
      expect(c1.access, ChildAccess.adult, reason: 'v2 için bilinen erişim yok');

      await first.signOut();
      expect((await CacheStore.create()).readJson(ChildAccessController.cacheKey), isNull);
    });
  });

  test('çıkışta silinir; çıkış sürerken gelen yanıt yazılmaz', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    calls.single.complete(const Success(_child));
    await settle();
    expect(controller.isChild, isTrue);
    final pending = controller.refresh();
    await session.signOut();
    expect(controller.access, ChildAccess.adult);
    calls.last.complete(const Success(_child));
    await pending;
    expect(controller.access, ChildAccess.adult);
  });

  test('başka hesapla giriş: önceki erişim hemen silinir, yeniden okunur', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    calls.single.complete(const Success(_child));
    await settle();
    await session.signIn(accessToken: 'b', refreshToken: 'r2', user: const SessionUser(id: 'v2', firstName: 'Ali', lastName: 'K'));
    expect(controller.access, ChildAccess.adult);
    expect(calls, hasLength(2));
    calls.last.complete(const Success(ChildAccess.adult));
    await settle();
    expect(controller.isChild, isFalse);
  });

  test('403 cocuk.izin_kapali: yeniden okunur; aynı anda gelenler tek okumaya iner', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    calls.single.complete(const Success(ChildAccess(isChild: true, permissions: ChildAccess.allPermissions)));
    await settle();
    controller
      ..onPermissionOff()
      ..onPermissionOff()
      ..onPermissionOff();
    expect(calls, hasLength(2));
    calls.last.complete(const Success(_child));
    await settle();
    expect(controller.allows(ChildPermission.opportunity), isFalse);
    now = now.add(const Duration(seconds: 5));
    controller.onPermissionOff();
    expect(calls, hasLength(3));
    calls.last.complete(const Success(_child));
    await settle();
  });

  test('kısıt 403: yalnız çocukta ve GET dışı işlemde bildirilir (site cocukKisitOlayi)', () async {
    final seen = <ChildRestriction?>[];
    controller.restriction.addListener(() => seen.add(controller.restriction.value));
    const post = ChildRestriction(code: ChildProfileCodes.parentRequired, method: 'POST');
    controller.onRestricted(post);
    expect(seen, isEmpty, reason: 'yetişkin');

    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    calls.single.complete(const Success(_child));
    await settle();
    controller.onRestricted(const ChildRestriction(code: ChildProfileCodes.parentRequired, method: 'GET'));
    expect(seen, isEmpty, reason: 'GET: ekran kendi boş/kapalı durumunu gösterir');
    controller.onRestricted(post);
    controller.onRestricted(post);
    expect(seen.whereType<ChildRestriction>(), [post, post], reason: 'aynı kısıt yeniden gelirse yine açılır');
  });

  test('süren okuma varken yenileme istenirse bittikten sonra bir kez daha okunur', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    final first = controller.refresh(); // girişin okuması sürüyor: aynı uçuşa katılır, ardından bir tur daha
    expect(calls, hasLength(1));
    calls.first.complete(const Success(ChildAccess.adult));
    await settle();
    expect(calls, hasLength(2));
    calls.last.complete(const Success(_child));
    await first;
    expect(controller.isChild, isTrue);
  });

  test('ön plana dönüş: AppLifecycleListener ile yenilenir', () async {
    final c = ChildAccessController(
      session: session,
      fetch: () {
        final f = Completer<ApiResult<ChildAccess>>();
        calls.add(f);
        return f.future;
      },
    )..start();
    addTearDown(c.dispose);
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: _user);
    for (final f in calls) {
      if (!f.isCompleted) f.complete(const Success(ChildAccess.adult));
    }
    await settle();
    final before = calls.length;
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    // Her iki controller da (setUp'taki dinlemiyor) — yalnız `c` okur.
    expect(calls.length, before + 1);
    calls.last.complete(const Success(_child));
    await settle();
    expect(c.isChild, isTrue);
  });
}
