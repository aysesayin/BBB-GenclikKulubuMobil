import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/services/oidc_browser_flow.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/auth_requests.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_auth_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBrowser implements OidcBrowserFlow {
  _FakeBrowser({this.cancel = false});
  final bool cancel;
  Uri? opened;
  Duration? timeout;
  Uri? logout;

  @override
  void start() {}

  @override
  Stream<OidcReturn> get lateReturns => const Stream.empty();

  @override
  Future<OidcReturn> authorize(Uri authorizeUrl, {Duration timeout = const Duration(minutes: 5)}) async {
    opened = authorizeUrl;
    this.timeout = timeout;
    if (cancel) throw const OidcCancelled('user');
    return const OidcReturn(code: 'kod-1', state: 'durum-1');
  }

  @override
  Future<void> openLogout(Uri logoutUrl) async => logout = logoutUrl;
}

/// Bellek içi güvenli depo (platform kanalı yok).
class _MemorySecure extends SecureStorage {
  _MemorySecure() : super(const FlutterSecureStorage());
  final Map<String, String> _m = {};
  @override
  Future<String?> get accessToken async => _m['access'];
  @override
  Future<String?> get refreshToken async => _m['refresh'];
  @override
  Future<DateTime?> get accessExpiry async => _m['exp'] == null ? null : DateTime.tryParse(_m['exp']!);
  @override
  Future<String?> get sessionId async => _m['sid'];
  @override
  Future<void> saveTokens({required String access, required String refresh, DateTime? accessExpiry, String? sessionId}) async {
    _m['access'] = access;
    _m['refresh'] = refresh;
    if (accessExpiry != null) _m['exp'] = accessExpiry.toIso8601String();
    if (sessionId != null) _m['sid'] = sessionId;
  }

  @override
  Future<void> clearTokens() async => _m.clear();
}

/// Yazma hep başarısız (bozuk anahtar deposu).
class _BrokenSecure extends _MemorySecure {
  @override
  Future<void> saveTokens({required String access, required String refresh, DateTime? accessExpiry, String? sessionId}) async =>
      throw StateError('depo yazılamadı');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<RequestOptions> calls;

  /// [staleStateOnce]: ilk callback sunucudaki 10 dk'lık `state` ömrü dolmuş gibi 401 `giris.durum_gecersiz` döner.
  /// [mobileClosed]: sunucuda mobil dönüş adresi yok — `baslat {mobil:true}` 422 `merkezi_kimlik.mobil_kapali`.
  Future<LiveAuthService> service(
    _FakeBrowser browser,
    SecureStorage secure, {
    bool staleStateOnce = false,
    bool mobileClosed = false,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    calls = [];
    var stale = staleStateOnce;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          if (stale && o.path == '/auth/bursa-hesap/callback') {
            stale = false;
            final problem = {'title': 'Giriş oturumu geçersiz', 'status': 401, 'kod': 'giris.durum_gecersiz'};
            final response = Response<Object?>(requestOptions: o, statusCode: 401, data: problem);
            h.reject(DioException(requestOptions: o, response: response, type: DioExceptionType.badResponse), true);
            return;
          }
          if (mobileClosed && o.path == '/auth/bursa-hesap/baslat' && (o.data as Map)['mobil'] == true) {
            final problem = {'title': 'Mobil giriş kapalı', 'status': 422, 'kod': 'merkezi_kimlik.mobil_kapali'};
            final response = Response<Object?>(requestOptions: o, statusCode: 422, data: problem);
            h.reject(DioException(requestOptions: o, response: response, type: DioExceptionType.badResponse), true);
            return;
          }
          final body = switch (o.path) {
            '/auth/bursa-hesap/baslat' => {'redirectUrl': 'https://hesap.test/connect/authorize?state=durum-1'},
            '/auth/bursa-hesap/callback' => {
              'accessToken': 'acc',
              'accessTokenBitis': '2099-01-01T00:00:00Z',
              'refreshToken': 'ref',
              'refreshTokenBitis': '2099-02-01T00:00:00Z',
              'oturumId': 'otm-1',
            },
            '/profil' => {'id': 'vat-1', 'ad': 'Ayşe', 'soyad': 'Su', 'tcNoMaskeli': null},
            '/auth/bursa-hesap/cikis' => {'cikisAdresi': 'https://hesap.test/connect/logout?x=1'},
            '/auth/bursa-hesap/cocuklar/yenile' => [
              {'id': 'cocuk-1', 'ebeveynId': 'vat-1', 'ad': 'Elif', 'soyad': 'Yılmaz', 'dogumTarihi': '2014-05-17', 'yas': 12},
            ],
            _ => {'title': 'yok', 'status': 404, 'kod': 'yok'},
          };
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
        },
      ),
    );
    return LiveAuthService(
      DioClient(dio: dio, cache: cache, envelope: false),
      browser: browser,
      secure: secure,
    );
  }

  test('Bursa Hesabı turu: baslat → tarayıcı → callback → profil → oturum', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    final s = await service(browser, secure);
    final r = await s.bursaHesapLogin();
    final session = (r as Success).data;
    expect(browser.opened.toString(), contains('hesap.test/connect/authorize'));
    expect(browser.timeout, const Duration(minutes: 5));
    expect(session.user.firstName, 'Ayşe');
    expect(session.accessToken, 'acc');
    expect(await secure.accessToken, 'acc');
    expect(await secure.sessionId, 'otm-1');
    expect((await secure.accessExpiry)!.year, 2099);
    final cb = calls.firstWhere((c) => c.path == '/auth/bursa-hesap/callback');
    expect((cb.data as Map)['kod'], 'kod-1');
    expect((cb.data as Map)['durumToken'], 'durum-1');
    expect((calls.first.data as Map)['kayit'], isFalse);
    expect((calls.first.data as Map)['mobil'], isTrue, reason: 'mobil kanal: token kanal=MOBIL');
  });

  test('sunucuda mobil giriş kapalıysa (mobil_kapali) sitenin kanalıyla giriş yapılır', () async {
    final browser = _FakeBrowser();
    final s = await service(browser, _MemorySecure(), mobileClosed: true);
    final r = await s.bursaHesapLogin(register: true);
    expect((r as Success).data.accessToken, 'acc');
    expect(calls.map((c) => c.path).take(2), ['/auth/bursa-hesap/baslat', '/auth/bursa-hesap/baslat']);
    expect(calls[0].data, {'kayit': true, 'mobil': true});
    expect(calls[1].data, {'kayit': true, 'mobil': false});
    expect(browser.opened, isNotNull);
  });

  test('geç dönüş (giriş ekranı artık beklemiyor): tarayıcı açılmadan aynı callback ile oturum kurulur', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    final s = await service(browser, secure);
    final r = await s.completeBursaHesapReturn(const OidcReturn(code: 'kod-9', state: 'durum-9'));
    expect((r as Success).data.user.firstName, 'Ayşe');
    expect(browser.opened, isNull);
    expect(calls.map((c) => c.path), ['/auth/bursa-hesap/callback', '/profil']);
    expect(calls.first.data, containsPair('kod', 'kod-9'));
    expect(calls.first.data, containsPair('durumToken', 'durum-9'));
    expect(await secure.accessToken, 'acc');
  });

  test('geç dönüşün state ömrü dolduysa (giris.durum_gecersiz) yeni giriş turu açılır ve oturum kurulur', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    final s = await service(browser, secure, staleStateOnce: true);
    final r = await s.completeBursaHesapReturn(const OidcReturn(code: 'kod-eski', state: 'durum-eski'));
    expect((r as Success).data.accessToken, 'acc');
    expect(browser.opened.toString(), contains('hesap.test/connect/authorize'));
    expect(browser.timeout, const Duration(seconds: 30), reason: 'merkezde oturum açık: kilit kısa sürmeli');
    expect(calls.map((c) => c.path), [
      '/auth/bursa-hesap/callback',
      '/auth/bursa-hesap/baslat',
      '/auth/bursa-hesap/callback',
      '/profil',
    ]);
    expect(calls[1].data, containsPair('kayit', false));
    expect(calls[2].data, containsPair('kod', 'kod-1'));
    expect(await secure.accessToken, 'acc');
  });

  test('çocuk eşitleme: gövdede uygulamanın yenileme jetonu, yanıt çocuk listesi; jeton yoksa istek yok', () async {
    final secure = _MemorySecure();
    await secure.saveTokens(access: 'acc', refresh: 'ref-9');
    final s = await service(_FakeBrowser(), secure);
    final kids = (await s.syncChildren()).dataOrNull!;
    expect(kids.single.displayName, 'Elif Y.');
    expect(kids.single.age, 12);
    expect(calls.single.method, 'POST');
    expect(calls.single.data, {'refreshToken': 'ref-9'});

    final guest = await service(_FakeBrowser(), _MemorySecure());
    expect((await guest.syncChildren() as Failure).error, isA<UnauthorizedException>());
    expect(calls, isEmpty);
  });

  test('oturum cihaza yazılamazsa giriş StorageException ile biter (uygulama çökmez)', () async {
    final s = await service(_FakeBrowser(), _BrokenSecure());
    final r = await s.bursaHesapLogin();
    expect((r as Failure).error, isA<StorageException>());
  });

  test('kayıt bayrağı baslat gövdesine gider', () async {
    final s = await service(_FakeBrowser(), _MemorySecure());
    await s.bursaHesapLogin(register: true);
    expect((calls.first.data as Map)['kayit'], isTrue);
  });

  test('tarayıcı iptali → CancelledException, token yazılmaz', () async {
    final secure = _MemorySecure();
    final s = await service(_FakeBrowser(cancel: true), secure);
    final r = await s.bursaHesapLogin();
    expect((r as Failure).error, isA<CancelledException>());
    expect(await secure.accessToken, isNull);
  });

  test('yerel giriş uçları canlıda kapalı', () async {
    final s = await service(_FakeBrowser(), _MemorySecure());
    final r = await s.login(const LoginRequest(method: LoginMethod.tckn, identifier: '1', password: 'x'));
    expect((r as Failure).error, isA<NotFoundException>());
    expect(calls, isEmpty);
  });

  test('çıkış: refresh token ile cikis → merkez adresi tarayıcıda', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    await secure.saveTokens(access: 'a', refresh: 'r');
    final s = await service(browser, secure);
    await s.signOutRemote();
    expect(browser.logout.toString(), contains('connect/logout'));
    expect((calls.single.data as Map)['refreshToken'], 'r');
  });
}
