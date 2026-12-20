import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/services/oidc_browser_flow.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_auth_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sırayla verilen sonuçlar: `String` → o nedenle iptal (`invalid_scope`, `user`…), `null` → başarılı dönüş.
class _ScriptedBrowser implements OidcBrowserFlow {
  _ScriptedBrowser(this.script);
  final List<String?> script;
  final opened = <Uri>[];

  @override
  Future<OidcReturn> authorize(Uri authorizeUrl) async {
    opened.add(authorizeUrl);
    final reason = script.isEmpty ? null : script.removeAt(0);
    if (reason != null) throw OidcCancelled(reason);
    return OidcReturn(code: 'kod-1', state: authorizeUrl.queryParameters['state'] ?? '');
  }

  @override
  Future<void> signOut() async {}
}

class _MemorySecure extends SecureStorage {
  _MemorySecure() : super(const FlutterSecureStorage());
  final Map<String, String> _m = {};
  @override
  Future<String?> get accessToken async => _m['access'];
  @override
  Future<String?> get refreshToken async => _m['refresh'];
  @override
  Future<DateTime?> get accessExpiry async => null;
  @override
  Future<String?> get sessionId async => _m['sid'];
  @override
  Future<void> saveTokens({required String access, required String refresh, DateTime? accessExpiry, String? sessionId}) async {
    _m['access'] = access;
    _m['refresh'] = refresh;
    if (sessionId != null) _m['sid'] = sessionId;
  }

  @override
  Future<void> clearTokens() async => _m.clear();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<RequestOptions> calls;

  /// [rejectSecond]: sunucu ikinci `scope-reddi` isteğini 422 `merkezi_kimlik.scope_reddedildi` ile reddeder.
  Future<LiveAuthService> service(_ScriptedBrowser browser, {bool rejectSecond = true}) async {
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    calls = [];
    var scopeCalls = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          if (o.path == '/auth/bursa-hesap/scope-reddi' && ++scopeCalls > 1 && rejectSecond) {
            final problem = {'title': 'Reddedildi', 'status': 422, 'kod': 'merkezi_kimlik.scope_reddedildi'};
            h.reject(
              DioException(
                requestOptions: o,
                response: Response<Object?>(requestOptions: o, statusCode: 422, data: problem),
                type: DioExceptionType.badResponse,
              ),
              true,
            );
            return;
          }
          final body = switch (o.path) {
            '/auth/bursa-hesap/baslat' => {'redirectUrl': 'https://hesap.bursa.bel.tr/connect/authorize?state=durum-1&scope=openid+ogrenim'},
            '/auth/bursa-hesap/scope-reddi' => {'redirectUrl': 'https://hesap.bursa.bel.tr/connect/authorize?state=durum-2&scope=openid'},
            '/auth/bursa-hesap/callback' => {'accessToken': 'acc', 'refreshToken': 'ref', 'oturumId': 'otm-1'},
            '/profil' => {'id': 'vat-1', 'ad': 'Ayşe', 'soyad': 'Su'},
            _ => {'title': 'yok', 'status': 404, 'kod': 'yok'},
          };
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
        },
      ),
    );
    return LiveAuthService(DioClient(dio: dio, cache: await CacheStore.create(), envelope: false), browser: browser, secure: _MemorySecure());
  }

  Iterable<String> paths() => calls.map((c) => c.path);

  test('invalid_scope: scope-reddi ile yeni adres aynı pencerede açılır, giriş tamamlanır', () async {
    final browser = _ScriptedBrowser(['invalid_scope']);
    final s = await service(browser);
    final r = await s.bursaHesapLogin();
    expect(r, isA<Success>());
    expect(browser.opened.map((u) => u.queryParameters['state']), ['durum-1', 'durum-2']);
    final reject = calls.firstWhere((c) => c.path == '/auth/bursa-hesap/scope-reddi');
    expect(reject.data, {'durumToken': 'durum-1'});
    final callback = calls.firstWhere((c) => c.path == '/auth/bursa-hesap/callback');
    expect((callback.data as Map)['durumToken'], 'durum-2');
  });

  test('ikinci ret: sunucunun 422 scope_reddedildi hatası döner', () async {
    final browser = _ScriptedBrowser(['invalid_scope', 'invalid_scope']);
    final s = await service(browser);
    final r = await s.bursaHesapLogin();
    expect((r as Failure).error, isA<ValidationException>().having((e) => e.code, 'code', 'merkezi_kimlik.scope_reddedildi'));
    expect(paths().where((p) => p == '/auth/bursa-hesap/callback'), isEmpty);
  });

  test('kişi pencereyi kapattı: scope-reddi çağrılmaz, iptal', () async {
    final browser = _ScriptedBrowser(['user']);
    final s = await service(browser);
    final r = await s.bursaHesapLogin();
    expect((r as Failure).error, isA<CancelledException>());
    expect(paths(), isNot(contains('/auth/bursa-hesap/scope-reddi')));
    expect(browser.opened, hasLength(1));
  });
}
