import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/live_token_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/network/live_dio.dart';
import 'package:bbb_genclik_kulubu_app/core/network/token_refresher.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sahte canlı sunucu, `TokenYenileHandler` gibi davranır: her yenilemede yeni jeton çifti üretilir, eski yenileme
/// jetonu geçersizleşir (döndürme). Geçerli erişim jetonu taşımayan istek 401 alır.
class _Server implements HttpClientAdapter {
  /// Sunucunun kabul ettiği erişim jetonu; null → istemcideki jetonun süresi sunucuda dolmuş.
  String? validAccess = 'a0';
  String validRefresh = 'r0';
  int refreshCalls = 0;

  /// Gelen istekler: `yol jeton` (jetonsuzsa `-`).
  final log = <String>[];

  /// Oturum uçlarının "bu cihaz" için taşıdığı yenileme jetonu (başlık ya da gövde): `yol jeton`.
  final current = <String>[];

  /// Yenileme ucunun yanıtı: null → normal; durum kodu → o hata; [offline] → bağlantı hatası.
  int? refreshStatus;
  static const offline = -1;

  /// Hata yanıtındaki `kod` (null → gövdede kod yok, ör. WAF'ın düz 403'ü).
  String? refreshCode = 'oturum.gecersiz';

  /// Bu yollar geçerli jetonla da 500 döner.
  final failing = <String>{};

  /// Yanıt gecikmesi (eş zamanlılık senaryoları).
  final delays = <String, Duration>{};

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final auth = o.headers['Authorization'] as String?;
    log.add('${o.path} ${auth ?? '-'}');
    if (o.headers[LiveTokenInterceptor.currentRefreshHeader] case final String t) current.add('${o.path} $t');
    if (o.data case {LiveTokenInterceptor.currentRefreshField: final String t}) current.add('${o.path} $t');
    if (o.path.startsWith(LiveEndpoints.childSessionPrefix)) {
      if (o.data case {LiveTokenInterceptor.childSessionRefreshField: final String t}) current.add('${o.path} body:$t');
    }
    await Future<void>.delayed(delays[o.path] ?? Duration.zero);
    if (o.path == LiveEndpoints.refreshToken) return _refresh(o);
    if (validAccess == null || auth != 'Bearer $validAccess') return _json(401, {'status': 401, 'kod': 'yetkisiz'});
    if (failing.contains(o.path)) return _json(500, {'status': 500});
    return _json(200, {'yol': o.path});
  }

  Future<ResponseBody> _refresh(RequestOptions o) async {
    refreshCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (refreshStatus == offline) throw DioException.connectionError(requestOptions: o, reason: 'çevrimdışı');
    if (refreshStatus case final status?) return _json(status, {'status': status, 'kod': ?refreshCode});
    if ((o.data as Map)['refreshToken'] != validRefresh) return _json(401, {'status': 401, 'kod': 'oturum.gecersiz'});
    validAccess = 'a$refreshCalls';
    validRefresh = 'r$refreshCalls';
    return _json(200, {
      'accessToken': validAccess,
      'accessTokenBitis': DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
      'refreshToken': validRefresh,
      'oturumId': 'oturum-1',
    });
  }

  static ResponseBody _json(int status, Object body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

/// Kilitlenme gerilemesi: eski kurulumda (yenileme, kuyruklu önleyicinin içinden aynı Dio ile) bu senaryolardaki
/// istekler hiç sonuçlanmıyordu. Her istek [timeout] ile beklenir; takılırsa test TimeoutException ile düşer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const timeout = Duration(seconds: 5);
  late _Server server;
  late SecureStorage secure;
  late SessionController session;
  late Dio dio;

  /// Girişli kullanıcı (jetonlar a0 / r0). [expiry]: erişim jetonunun bitişi (canlı `accessTokenBitis`); yoksa bilinmiyor.
  Future<void> signedIn({DateTime? expiry}) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    secure = SecureStorage();
    session = SessionController(secure: secure, cache: await CacheStore.create());
    await session.signIn(accessToken: 'a0', refreshToken: 'r0', user: const SessionUser(id: 'v1', firstName: 'Deniz', lastName: 'Y'));
    if (expiry != null) await secure.saveTokens(access: 'a0', refresh: 'r0', accessExpiry: expiry);
    server = _Server();
    dio = createLiveDio(baseUrl: 'https://live.test/api/v1', secure: secure, session: session, adapter: server);
  }

  Future<DioException> failure(String path) async {
    try {
      await dio.get<Object?>(path).timeout(timeout);
    } on DioException catch (e) {
      return e;
    }
    fail('$path hata vermeliydi');
  }

  final expired = DateTime.now().toUtc().subtract(const Duration(minutes: 1));

  group('istek öncesi yenileme (bitişi geçen / yaklaşan jeton)', () {
    test('istek takılmaz: jeton bir kez yenilenir, istek yeni jetonla gider', () async {
      await signedIn(expiry: expired);
      final res = await dio.get<Object?>('/profil').timeout(timeout);
      expect(res.statusCode, 200);
      // Yenileme ayrı istemciden, Authorization başlığı olmadan gider.
      expect(server.log, ['/auth/token-yenile -', '/profil Bearer a1']);
      expect(await secure.refreshToken, 'r1');
      expect((await secure.accessExpiry)!.isAfter(DateTime.now().toUtc()), isTrue);
      expect(session.isAuthenticated, isTrue);
    });

    test('eş zamanlı istekler tek yenilemeyi paylaşır; döndürülen jeton oturumu düşürmez', () async {
      await signedIn(expiry: expired);
      final res = await Future.wait([for (final p in ['/a', '/b', '/c']) dio.get<Object?>(p)]).timeout(timeout);
      expect(res.map((r) => r.statusCode), everyElement(200));
      expect(server.refreshCalls, 1);
      expect(session.isAuthenticated, isTrue);
    });

    test('sunucu reddederse oturum kapanır; istek misafir olarak gider', () async {
      await signedIn(expiry: expired);
      server.refreshStatus = 401;
      final e = await failure('/profil');
      expect(e.response?.statusCode, 401);
      expect(server.refreshCalls, 1);
      expect(server.log.last, '/profil -');
      expect(session.isGuest, isTrue);
      expect(await secure.refreshToken, isNull);
    });

    test('oturum uçları gönderim anındaki yenileme jetonunu taşır (çağıranın okuduğu jeton eskimiş)', () async {
      await signedIn(expiry: expired);
      final header = Options(headers: {LiveTokenInterceptor.currentRefreshHeader: 'r0'});
      await dio.get<Object?>(LiveEndpoints.sessions, options: header).timeout(timeout);
      await dio.post<Object?>(LiveEndpoints.closeOtherSessions, data: {LiveTokenInterceptor.currentRefreshField: 'r0'}).timeout(timeout);
      expect(server.refreshCalls, 1);
      expect(server.current, ['${LiveEndpoints.sessions} r1', '${LiveEndpoints.closeOtherSessions} r1']);
    });

    test('çocuk oturumu uçları (cocuk-oturumu/*) gövdedeki refreshToken\'ı gönderim anında günceller', () async {
      await signedIn(expiry: expired);
      await dio.post<Object?>(LiveEndpoints.childSignOut, data: {'refreshToken': 'r0', 'pin': '2580'}).timeout(timeout);
      expect(server.refreshCalls, 1);
      expect(server.current, ['${LiveEndpoints.childSignOut} body:r1']);
    });

    test('auth uçları (çıkış) yenileme tetiklemez: gövdedeki yenileme jetonu geçerli kalır', () async {
      await signedIn(expiry: expired);
      final res = await dio.post<Object?>('/auth/bursa-hesap/cikis', data: {'refreshToken': 'r0'}).timeout(timeout);
      expect(res.statusCode, 200);
      expect(server.refreshCalls, 0);
    });
  });

  group('401 sonrası yenileme', () {
    test('jeton yenilenir, istek bir kez tekrarlanır', () async {
      await signedIn();
      server.validAccess = null; // a0'ın süresi sunucuda dolmuş
      final res = await dio.get<Object?>('/profil').timeout(timeout);
      expect(res.statusCode, 200);
      expect(server.log, ['/profil Bearer a0', '/auth/token-yenile -', '/profil Bearer a1']);
    });

    test('eş zamanlı 401\'ler tek yenilemeyi paylaşır; yenilemeden sonra gelen 401 yeniden yenilemez', () async {
      await signedIn();
      server
        ..validAccess = null
        ..delays['/c'] = const Duration(milliseconds: 100); // /c'nin 401'i yenileme bittikten sonra gelir
      final res = await Future.wait([for (final p in ['/a', '/b', '/c']) dio.get<Object?>(p)]).timeout(timeout);
      expect(res.map((r) => r.statusCode), everyElement(200));
      expect(server.refreshCalls, 1);
      expect(session.isAuthenticated, isTrue);
    });

    for (final (status, code) in [(401, 'oturum.gecersiz'), (403, 'vatandas.yasakli'), (403, 'kullanici.pasif')]) {
      test('yenileme kesin reddedilirse ($status $code) oturum kapanır, istek 401 ile döner', () async {
        await signedIn();
        server
          ..validAccess = null
          ..refreshStatus = status
          ..refreshCode = code;
        final e = await failure('/profil');
        expect(e.response?.statusCode, 401);
        expect(session.isGuest, isTrue);
        expect(await secure.accessToken, isNull);
      });
    }

    for (final (name, status, code) in [
      ('bağlantı yok', _Server.offline, null),
      ('sunucu hatası', 503, null),
      ('hız sınırı', 429, 'istek.cok_fazla'),
      ('kodsuz 403 (WAF)', 403, null),
      ('başka kodlu 403', 403, 'yetki.yok'),
      ('400', 400, null),
    ]) {
      test('yenilemede $name: oturum korunur, istek hatayla döner', () async {
        await signedIn();
        server
          ..validAccess = null
          ..refreshStatus = status
          ..refreshCode = code;
        final e = await failure('/profil');
        expect(e.response?.statusCode, 401);
        expect(session.isAuthenticated, isTrue);
        expect(await secure.refreshToken, 'r0');
      });
    }

    test('tekrar isteği de hata verirse takılmaz, oturum korunur', () async {
      await signedIn();
      server
        ..validAccess = null
        ..failing.add('/profil');
      final e = await failure('/profil');
      expect(e.response?.statusCode, 500);
      expect(server.refreshCalls, 1);
      expect(session.isAuthenticated, isTrue);
    });

    test('oturum ucunun tekrarı yenilemede dönen jetonla gider (bu cihaz kapanmaz)', () async {
      await signedIn();
      server.validAccess = null;
      final res = await dio
          .post<Object?>(LiveEndpoints.closeOtherSessions, data: {LiveTokenInterceptor.currentRefreshField: 'r0'})
          .timeout(timeout);
      expect(res.statusCode, 200);
      expect(server.current, ['${LiveEndpoints.closeOtherSessions} r0', '${LiveEndpoints.closeOtherSessions} r1']);
    });

    test('çok parçalı gövde (belge yükleme) tekrar gönderilebilir', () async {
      await signedIn();
      server.validAccess = null;
      final form = FormData.fromMap({'dosya': MultipartFile.fromBytes([1, 2, 3], filename: 'belge.jpg')});
      final res = await dio.post<Object?>('/dosya/yukle', data: form).timeout(timeout);
      expect(res.statusCode, 200);
      expect(server.log.last, '/dosya/yukle Bearer a1');
    });
  });

  test('yenileme sürerken çıkış yapılırsa gelen jetonlar yazılmaz', () async {
    await signedIn();
    final refresher = TokenRefresher(
      dio: Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))..httpClientAdapter = server,
      secure: secure,
      path: LiveEndpoints.refreshToken,
    );
    final pending = refresher.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 5)); // istek sunucuda (yanıt 20 ms sonra)
    await session.signOut();
    expect(await pending.timeout(timeout), RefreshResult.failed);
    expect(await secure.accessToken, isNull);
  });
}
