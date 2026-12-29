import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/services/oidc_browser_flow.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/auth_requests.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/auth_session.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_auth_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBrowser implements OidcBrowserFlow {
  _FakeBrowser({this.cancel = false});
  final bool cancel;
  Uri? opened;
  int opens = 0;
  bool signedOut = false;

  @override
  Future<OidcReturn> authorize(Uri authorizeUrl) async {
    opened = authorizeUrl;
    opens++;
    if (cancel) throw const OidcCancelled('user');
    return const OidcReturn(code: 'kod-1', state: 'durum-1');
  }

  @override
  Future<void> signOut() async => signedOut = true;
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

  /// [staleStates]: ilk bu kadar callback sunucudaki 10 dk'lık `state` ömrü dolmuş gibi 401 `giris.durum_gecersiz` döner.
  /// [mobileClosed]: sunucuda mobil dönüş adresi yok — `baslat {mobil:true}` 422 `merkezi_kimlik.mobil_kapali`.
  Future<LiveAuthService> service(
    _FakeBrowser browser,
    SecureStorage secure, {
    int staleStates = 0,
    bool mobileClosed = false,
    int expiredLogouts = 0,
    bool logoutNeedsApproval = false,
    String startUrl = 'https://hesap.bursa.bel.tr/connect/authorize?state=durum-1',
  }) async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    calls = [];
    var stale = staleStates;
    var expired = expiredLogouts;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          if (stale > 0 && o.path == '/auth/bursa-hesap/callback') {
            stale--;
            final problem = {'title': 'Giriş oturumu geçersiz', 'status': 401, 'kod': 'giris.durum_gecersiz'};
            final response = Response<Object?>(requestOptions: o, statusCode: 401, data: problem);
            h.reject(DioException(requestOptions: o, response: response, type: DioExceptionType.badResponse), true);
            return;
          }
          if (expired > 0 && o.path == '/auth/bursa-hesap/cikis') {
            expired--;
            final response = Response<Object?>(requestOptions: o, statusCode: 401, data: {'title': 'Yetkisiz', 'status': 401});
            h.reject(DioException(requestOptions: o, response: response, type: DioExceptionType.badResponse), true);
            return;
          }
          if (logoutNeedsApproval && o.path == '/auth/bursa-hesap/cikis') {
            final problem = {'title': 'Çıkış onayı gerekli', 'status': 403, 'kod': 'cocuk.cikis_onayi_gerekli'};
            final response = Response<Object?>(requestOptions: o, statusCode: 403, data: problem);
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
            '/auth/bursa-hesap/baslat' => {'redirectUrl': startUrl},
            '/auth/bursa-hesap/callback' => {
              'accessToken': 'acc',
              'accessTokenBitis': '2099-01-01T00:00:00Z',
              'refreshToken': 'ref',
              'refreshTokenBitis': '2099-02-01T00:00:00Z',
              'oturumId': 'otm-1',
            },
            '/profil' => {'id': 'vat-1', 'ad': 'Ayşe', 'soyad': 'Su', 'tcNoMaskeli': null, 'avatarUrl': 'https://hesap.test/a1.webp'},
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
    expect(browser.opened.toString(), contains('hesap.bursa.bel.tr/connect/authorize'));
    expect(browser.opens, 1);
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

  test('uygulamadan giriş açık mı: yalnız baslat {mobil:true} sorulur, pencere açılmaz', () async {
    final browser = _FakeBrowser();
    expect(await (await service(browser, _MemorySecure(), mobileClosed: true)).mobileLoginOpen(), isFalse);
    expect(calls.single.data, {'kayit': false, 'mobil': true});
    expect(await (await service(browser, _MemorySecure())).mobileLoginOpen(), isTrue);
    expect(browser.opens, 0);
  });

  test('giriş bir kez yapılır: uygulama kapanıp açılınca oturum geri yüklenir, giriş penceresi yeniden açılmaz', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    final s = await service(browser, secure);
    final session = ((await s.bursaHesapLogin()) as Success<AuthSession>).data;
    // Giriş ekranının yaptığı gibi oturum açılır (jetonlar güvenli depoda, kişi özeti yerel ayarlarda).
    await SessionController(secure: secure, cache: await CacheStore.create())
        .signIn(accessToken: session.accessToken, refreshToken: session.refreshToken, user: session.user.toSessionUser());

    // Uygulama kapanıp yeniden açılır: yeni süreç, aynı cihaz depoları; açılış ekranı oturumu geri yükler.
    final reopened = SessionController(secure: secure, cache: await CacheStore.create());
    await reopened.restore();
    expect(reopened.isAuthenticated, isTrue);
    expect(reopened.user?.firstName, 'Ayşe');
    expect(reopened.user?.avatarUrl, 'https://hesap.test/a1.webp', reason: 'başlıktaki avatar girişten itibaren görünür');
    expect(await secure.refreshToken, 'ref');
    expect(browser.opens, 1, reason: 'şifre yalnız ilk girişte sorulur');
  });

  test('kayıt state ömrünü aştıysa (giris.durum_gecersiz) bir kez yeni giriş turu açılır ve oturum kurulur', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    final s = await service(browser, secure, staleStates: 1);
    final r = await s.bursaHesapLogin(register: true);
    expect((r as Success).data.accessToken, 'acc');
    expect(browser.opens, 2, reason: 'merkezde oturum açık: ikinci tur pencerede form göstermeden döner');
    expect(calls.map((c) => c.path), [
      '/auth/bursa-hesap/baslat',
      '/auth/bursa-hesap/callback',
      '/auth/bursa-hesap/baslat',
      '/auth/bursa-hesap/callback',
      '/profil',
    ]);
    expect(calls[0].data, containsPair('kayit', true));
    expect(calls[2].data, containsPair('kayit', false), reason: 'hesap açıldı: ikinci tur giriş');
    expect(await secure.accessToken, 'acc');
  });

  test('state ömrü ikinci turda da dolduysa yeniden denenmez, hata döner', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    final s = await service(browser, secure, staleStates: 2);
    final r = await s.bursaHesapLogin();
    expect((r as Failure).error, isA<UnauthorizedException>());
    expect(browser.opens, 2);
    expect(await secure.accessToken, isNull);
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

  test('çıkış: refresh token ile cikis, giriş penceresinin çerezleri silinir (merkez adresi açılmaz)', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    await secure.saveTokens(access: 'a', refresh: 'r');
    final s = await service(browser, secure);
    await s.signOutRemote();
    expect(calls.single.path, '/auth/bursa-hesap/cikis');
    expect((calls.single.data as Map)['refreshToken'], 'r');
    expect(browser.signedOut, isTrue);
    expect(browser.opened, isNull);
  });

  group('yetkilendirme adresi pencerede açılmadan denetlenir (https + Bursa Hesabı alanı)', () {
    for (final bad in [
      'http://hesap.bursa.bel.tr/connect/authorize?state=durum-1',
      'https://hesap.bursa.bel.tr.kotu.test/connect/authorize?state=durum-1',
      'https://kotu.test/connect/authorize?state=durum-1',
      'javascript:alert(1)',
    ]) {
      test(bad, () async {
        final browser = _FakeBrowser();
        final s = await service(browser, _MemorySecure(), startUrl: bad);
        final r = await s.bursaHesapLogin();
        expect(r.errorOrNull?.code, LiveAuthService.unsafeRedirectCode);
        expect(browser.opened, isNull, reason: 'güvensiz adres pencerede açılmaz');
        expect(calls.where((c) => c.path == '/auth/bursa-hesap/callback'), isEmpty);
      });
    }

    test('alt alan (ör. giris.hesap.bursa.bel.tr) kabul edilir; adres yoksa ParseException', () {
      expect(
        LiveAuthService.authorizeUrlOf({'redirectUrl': 'https://giris.hesap.bursa.bel.tr/connect/authorize?state=s'}).dataOrNull?.host,
        'giris.hesap.bursa.bel.tr',
      );
      expect(LiveAuthService.authorizeUrlOf({}).errorOrNull, isA<ParseException>());
    });
  });

  test('çıkış: erişim jetonu bitmişse (401) okuma jetonu yeniler, çıkış bir kez daha denenir', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    await secure.saveTokens(access: 'a', refresh: 'r');
    final s = await service(browser, secure, expiredLogouts: 1);
    await s.signOutRemote();
    expect(calls.map((c) => c.path), ['/auth/bursa-hesap/cikis', '/profil', '/auth/bursa-hesap/cikis']);
    expect(browser.signedOut, isTrue);
  });

  test('çıkış: ikinci deneme de 401 alırsa döngü yok, pencere yine temizlenir', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    await secure.saveTokens(access: 'a', refresh: 'r');
    final s = await service(browser, secure, expiredLogouts: 5);
    await s.signOutRemote();
    expect(calls.where((c) => c.path == '/auth/bursa-hesap/cikis'), hasLength(2));
    expect(browser.signedOut, isTrue);
  });

  test('çıkış: jeton yoksa sunucuya gidilmez ama pencerenin çerezleri yine silinir', () async {
    final browser = _FakeBrowser();
    final s = await service(browser, _MemorySecure());
    await s.signOutRemote();
    expect(calls, isEmpty);
    expect(browser.signedOut, isTrue);
  });

  test('çıkış: 403 cocuk.cikis_onayi_gerekli → ChildLogoutApprovalRequired (yerel oturum silinmez), yeniden denenmez', () async {
    final browser = _FakeBrowser();
    final secure = _MemorySecure();
    await secure.saveTokens(access: 'a', refresh: 'r');
    final s = await service(browser, secure, logoutNeedsApproval: true);
    await expectLater(s.signOutRemote(), throwsA(isA<ChildLogoutApprovalRequired>()));
    expect(calls.map((c) => c.path), ['/auth/bursa-hesap/cikis']);
    expect(await secure.refreshToken, 'r', reason: 'jetonlar sunucu onayı olmadan silinmez');
  });
}
