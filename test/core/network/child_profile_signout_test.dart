import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/child_access_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/network/live_dio.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sahte sunucu: [requestStatus]/[requestCode] her uca, [refreshStatus]/[refreshCode] `token-yenile`'ye döner.
class _Server implements HttpClientAdapter {
  int requestStatus = 200;
  String? requestCode;
  int refreshStatus = 200;
  String? refreshCode;
  int refreshCalls = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (o.path == LiveEndpoints.refreshToken) {
      refreshCalls++;
      if (refreshStatus != 200) return _json(refreshStatus, {'status': refreshStatus, 'kod': ?refreshCode});
      // Başka cihaz kaldırıldı: bu cihazın oturumu yenilenir, istek yeni jetonla geçer.
      requestStatus = 200;
      return _json(200, {'accessToken': 'a1', 'refreshToken': 'r1', 'oturumId': 'o1'});
    }
    if (requestStatus != 200) return _json(requestStatus, {'status': requestStatus, 'kod': ?requestCode, 'izin': 'OYUN'});
    return _json(200, {'yol': o.path});
  }

  static ResponseBody _json(int status, Object body) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});

  @override
  void close({bool force = false}) {}
}

/// 401 `cocuk.oturum_kapandi` / `cocuk.profil_sona_erdi`: düz 401 kuralı (bir kez yenile, olmazsa çıkış) değişmez;
/// oturum nedenini taşır, giriş ekranı onu söyler. 403 `cocuk.izin_kapali` oturumu kapatmaz, erişimi yeniletir.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const timeout = Duration(seconds: 5);
  late _Server server;
  late SessionController session;
  late Dio dio;
  late int permissionOff;
  late List<ChildRestriction> restricted;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final secure = SecureStorage();
    session = SessionController(secure: secure, cache: await CacheStore.create());
    await session.signIn(accessToken: 'a0', refreshToken: 'r0', user: const SessionUser(id: 'c1', firstName: 'Ece', lastName: 'K'));
    server = _Server();
    permissionOff = 0;
    restricted = [];
    dio = createLiveDio(
      baseUrl: 'https://live.test/api/v1',
      secure: secure,
      session: session,
      adapter: server,
      onChildPermissionOff: () => permissionOff++,
      onChildRestricted: restricted.add,
    );
  });

  Future<DioException?> get(String path) async {
    try {
      await dio.get<Object?>(path).timeout(timeout);
      return null;
    } on DioException catch (e) {
      return e;
    }
  }

  test('veli cihazı kaldırdı: 401 oturum_kapandi → yenileme 401 oturum.gecersiz → çıkış, neden oturum_kapandi', () async {
    server
      ..requestStatus = 401
      ..requestCode = ChildProfileCodes.sessionClosed
      ..refreshStatus = 401
      ..refreshCode = 'oturum.gecersiz';
    expect(await get('/profil'), isNotNull);
    expect(server.refreshCalls, 1, reason: 'önce bir kez yenilenir');
    expect(session.isGuest, isTrue);
    expect(session.signOutReason, ChildProfileCodes.sessionClosed);
  });

  test('18 yaş: yenileme 401 profil_sona_erdi → çıkış, neden profil_sona_erdi', () async {
    server
      ..requestStatus = 401
      ..requestCode = 'yetkisiz'
      ..refreshStatus = 401
      ..refreshCode = ChildProfileCodes.profileExpired;
    await get('/profil');
    expect(session.isGuest, isTrue);
    expect(session.signOutReason, ChildProfileCodes.profileExpired);
  });

  test('öteki cihaz kaldırıldı: oturum_kapandi sonrası yenileme başarılı → oturum sürer, neden yok', () async {
    server
      ..requestStatus = 401
      ..requestCode = ChildProfileCodes.sessionClosed;
    expect(await get('/profil'), isNull);
    expect(session.isAuthenticated, isTrue);
    expect(session.signOutReason, isNull);
  });

  test('çocuk dışı ret (süresi dolmuş oturum) neden bırakmaz; yeni giriş nedeni siler', () async {
    server
      ..requestStatus = 401
      ..requestCode = 'yetkisiz'
      ..refreshStatus = 401
      ..refreshCode = 'oturum.gecersiz';
    await get('/profil');
    expect(session.isGuest, isTrue);
    expect(session.signOutReason, isNull);

    session.noteRejection(code: 'oturum.gecersiz', cause: ChildProfileCodes.sessionClosed);
    expect(session.signOutReason, ChildProfileCodes.sessionClosed);
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'c1', firstName: 'Ece', lastName: 'K'));
    expect(session.signOutReason, isNull);
  });

  test('kişinin kendi çıkışı neden göstermez', () async {
    session.noteRejection(code: ChildProfileCodes.profileExpired);
    await session.signOutEverywhere();
    expect(session.signOutReason, isNull);
  });

  test('403 izin_kapali: oturum açık kalır, erişim yenileme kancası çağrılır; veli_gerekli çağırmaz', () async {
    server
      ..requestStatus = 403
      ..requestCode = ChildProfileCodes.permissionOff;
    expect((await get('/oyunlar/ayarlar'))?.response?.statusCode, 403);
    expect(permissionOff, 1);
    expect(server.refreshCalls, 0);
    expect(session.isAuthenticated, isTrue);

    server.requestCode = ChildProfileCodes.parentRequired;
    await get('/odeme/baslat');
    expect(permissionOff, 1);
    expect(session.isAuthenticated, isTrue);
  });

  test('iki kısıt 403\'ü de yöntem ve izin ekiyle bildirilir (ortak "Velinin işi" kutusu); başka 403 bildirilmez', () async {
    server
      ..requestStatus = 403
      ..requestCode = ChildProfileCodes.permissionOff;
    await get('/oyunlar/ayarlar');
    server.requestCode = ChildProfileCodes.parentRequired;
    try {
      await dio.post<Object?>('/odeme/baslat').timeout(timeout);
    } on DioException catch (_) {}
    server.requestCode = 'yetki.yok';
    await get('/baska');
    expect(restricted.map((r) => (r.code, r.method, r.permission, r.permissionOff)), [
      (ChildProfileCodes.permissionOff, 'GET', 'OYUN', true),
      (ChildProfileCodes.parentRequired, 'POST', 'OYUN', false),
    ]);
  });
}
