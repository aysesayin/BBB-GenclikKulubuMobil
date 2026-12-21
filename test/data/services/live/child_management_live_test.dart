import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/mock_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_management_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/child_management_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_child_management_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/child_management_mapper.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Velinin çocuk yönetimi: alan adları (backend `CocukDtolari.cs`), uç yolları ve gövdeleri (`CocukProfiliController`).
class _Server {
  _Server(this.routes);
  final Map<String, Object? Function(RequestOptions o)> routes;
  final calls = <RequestOptions>[];

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final route = routes['${o.method} ${o.path}'];
          final body = route == null ? (404, {'kod': 'cocuk.bulunamadi'}) : route(o);
          if (body is (int, Map<String, Object?>)) {
            final res = Response<Object?>(requestOptions: o, statusCode: body.$1, data: body.$2);
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, data: body), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  }

  RequestOptions one(String method, String path) => calls.singleWhere((c) => c.method == method && c.path == path);
}

const _device = {
  'oturumId': 'o-1',
  'cihazTipi': 'ANDROID',
  'cihazAdi': 'Redmi Note 13',
  'baglamaYolu': 'KOD',
  'baglanmaAni': '2026-11-02T10:00:00Z',
  'sonKullanim': '2026-12-20T18:00:00Z',
};

const _access = {
  'izinler': [
    {'izin': 'HEDIYE', 'acik': false, 'veliAyari': null, 'kurumAcik': false, 'varsayilan': false},
    {'izin': 'OYUN', 'acik': true, 'veliAyari': true, 'kurumAcik': true, 'varsayilan': true},
    {'izin': 'YENI_BOLUM', 'acik': true, 'veliAyari': null, 'kurumAcik': true, 'varsayilan': true},
    {'izin': 'BUAN', 'acik': false, 'veliAyari': false, 'kurumAcik': true, 'varsayilan': true},
  ],
  'pinTanimli': true,
  'cihazSiniri': 3,
  'sonDegistirenVeliId': 'v-2',
  'sonDegisiklikAni': '2026-12-20T16:30:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mapper', () {
    test('erişim: bilinmeyen izin atlanır, izinler OYUN/BUAN/FIRSAT/HEDIYE sırasıyla; veliAyari null kalır', () {
      final a = ChildManagementMapper.access(_access);
      expect(a.permissions.map((s) => s.permission), [ChildPermission.game, ChildPermission.buan, ChildPermission.gift]);
      final gift = a.of(ChildPermission.gift)!;
      expect((gift.enabled, gift.parentSetting, gift.institutionAllows, gift.byDefault), (false, null, false, false));
      expect(a.of(ChildPermission.buan)!.parentSetting, isFalse);
      expect((a.pinSet, a.deviceLimit, a.lastChangedBy), (true, 3, 'v-2'));
      expect(a.lastChangedAt, DateTime.utc(2026, 12, 20, 16, 30));
    });

    test('erişim: eksik alanlar varsayılan, kurumAcik gelmezse anahtar açık sayılır', () {
      final a = ChildManagementMapper.access({
        'izinler': [
          {'izin': 'FIRSAT'},
          'bozuk',
        ],
      });
      final s = a.permissions.single;
      expect((s.permission, s.enabled, s.institutionAllows, s.parentSetting), (ChildPermission.opportunity, false, true, null));
      expect((a.pinSet, a.deviceLimit, a.lastChangedBy, a.lastChangedAt), (false, null, null, null));
      expect(ChildManagementMapper.access(const {}).permissions, isEmpty);
    });

    test('izin satırı: aynı izin iki kez gelirse ilki', () {
      final a = ChildManagementMapper.access({
        'izinler': [
          {'izin': 'OYUN', 'acik': true},
          {'izin': 'OYUN', 'acik': false},
        ],
      });
      expect(a.permissions.single.enabled, isTrue);
    });

    test('özet: bütün alanlar', () {
      final s = ChildManagementMapper.summary({
        'cocukProfilId': 'c-1',
        'ad': 'Deniz',
        'yas': 9,
        'sonGiris': '2026-12-21T18:00:00Z',
        'cihazlar': [_device, 'bozuk'],
        'cihazSiniri': 3,
        'erisim': _access,
        'buan': {'toplamKazanim': 1240, 'seviyeAdi': 'Kaşif', 'hediyeSayisi': 2},
        'sonFirsatlar': [
          {'firsatBasligi': 'Sinema', 'isOrtagiAdi': 'Ortak', 'talepAni': '2026-12-18T14:00:00Z'},
          {'firsatBasligi': '', 'isOrtagiAdi': 'Başlıksız'},
        ],
        'acikBasvuruSayisi': 2,
        'bekleyenCikisIstegi': 1,
      });
      expect((s.id, s.name, s.age, s.lastLogin), ('c-1', 'Deniz', 9, DateTime.utc(2026, 12, 21, 18)));
      expect(s.devices!.single.deviceName, 'Redmi Note 13');
      expect((s.deviceLimit, s.openApplications, s.pendingSignOutRequests), (3, 2, 1));
      expect((s.buan!.totalEarned, s.buan!.levelName, s.buan!.giftCount), (1240, 'Kaşif', 2));
      expect(s.recentOpportunities.single.title, 'Sinema');
      expect(s.recentOpportunities.single.partnerName, 'Ortak');
      expect(s.access!.pinSet, isTrue);
    });

    test('özet: eksik alanlar null (ekranda çizilmez); boş seviye adı null; kimlik yoksa FormatException', () {
      final s = ChildManagementMapper.summary({'cocukProfilId': 'c-1', 'buan': {'toplamKazanim': 0, 'seviyeAdi': ''}});
      expect((s.name, s.age, s.lastLogin, s.devices, s.deviceLimit, s.access, s.openApplications), (null, null, null, null, null, null, null));
      expect((s.buan!.totalEarned, s.buan!.levelName, s.buan!.giftCount), (0, null, null));
      expect(s.pendingSignOutRequests, 0);
      expect(s.recentOpportunities, isEmpty);
      expect(() => ChildManagementMapper.summary({'ad': 'X'}), throwsFormatException);
    });

    test('çıkış istekleri: kodu ya da süresi olmayan satır atlanır', () {
      final list = ChildManagementMapper.signOutRequests([
        {
          'istekId': 'i-1',
          'oturumId': 'o-1',
          'cihazAdi': 'Redmi',
          'kod': '482913',
          'olusturmaAni': '2026-12-21T18:00:00Z',
          'sonGecerlilik': '2026-12-21T18:10:00Z',
        },
        {'istekId': 'i-2', 'sonGecerlilik': '2026-12-21T18:10:00Z'},
        {'istekId': 'i-3', 'kod': '111222'},
        {'istekId': 'i-4', 'kod': '123123', 'sonGecerlilik': '2026-12-21T18:10:00Z'},
      ]);
      expect(list.map((r) => r.id), ['i-1', 'i-4']);
      final r = list.first;
      expect((r.code, r.sessionId, r.deviceName, r.expiresAt), ('482913', 'o-1', 'Redmi', DateTime.utc(2026, 12, 21, 18, 10)));
      expect(list.last.deviceName, isNull);
      expect(ChildManagementMapper.signOutRequests(null), isEmpty);
    });

    test('cihazlar: düz dizi; adı boş cihaz adsız', () {
      final list = ChildManagementMapper.devices([
        _device,
        {..._device, 'oturumId': 'o-2', 'cihazAdi': ' '},
      ]);
      expect(list.map((d) => d.sessionId), ['o-1', 'o-2']);
      expect(list.last.deviceName, isNull);
      expect(list.first.lastUsed, DateTime.utc(2026, 12, 20, 18));
    });
  });

  group('canlı uçlar', () {
    test('özet, cihazlar, istekler, erişim GET yolları', () async {
      final server = _Server({
        'GET /cocuklar/c-1/ozet': (_) => {'cocukProfilId': 'c-1', 'ad': 'Deniz'},
        'GET /cocuklar/c-1/oturumlar': (_) => [_device],
        'GET /cocuklar/c-1/cikis-istekleri': (_) => [
          {'istekId': 'i-1', 'kod': '482913', 'sonGecerlilik': '2026-12-21T18:10:00Z'},
        ],
        'GET /cocuklar/c-1/erisim': (_) => _access,
      });
      final repo = ChildManagementRepositoryImpl(LiveChildManagementService(await server.client()));
      expect((await repo.summary('c-1')).dataOrNull!.name, 'Deniz');
      expect((await repo.devices('c-1')).dataOrNull!.single.sessionId, 'o-1');
      expect((await repo.signOutRequests('c-1')).dataOrNull!.single.code, '482913');
      expect((await repo.permissions('c-1')).dataOrNull!.pinSet, isTrue);
    });

    test('kaldır: DELETE oturumlar/{oturumId} → 204', () async {
      final server = _Server({'DELETE /cocuklar/c-1/oturumlar/o-1': (_) => ''});
      final r = await LiveChildManagementService(await server.client()).removeDevice('c-1', 'o-1');
      expect(r, isA<Success<void>>());
      server.one('DELETE', '/cocuklar/c-1/oturumlar/o-1');
    });

    test('onayla: POST cikis-istekleri/{istekId}/onayla → 204; yanmış istek 404 cikis_istegi_yok', () async {
      final server = _Server({
        'POST /cocuklar/c-1/cikis-istekleri/i-1/onayla': (_) => '',
        'POST /cocuklar/c-1/cikis-istekleri/i-2/onayla': (_) => (404, {'kod': 'cocuk.cikis_istegi_yok'}),
      });
      final s = LiveChildManagementService(await server.client());
      expect(await s.approveSignOut('c-1', 'i-1'), isA<Success<void>>());
      final missing = await s.approveSignOut('c-1', 'i-2');
      expect((missing as Failure).error.code, ChildProfileCodes.logoutRequestMissing);
    });

    test('izin: PUT erisim {izinler: {OYUN: false}} yalnız değişen izinle; izin_gecersiz 400', () async {
      final server = _Server({'PUT /cocuklar/c-1/erisim': (_) => _access});
      final repo = ChildManagementRepositoryImpl(LiveChildManagementService(await server.client()));
      final r = await repo.updatePermissions('c-1', {ChildPermission.game: false});
      expect(r.dataOrNull!.permissions, hasLength(3));
      expect(server.one('PUT', '/cocuklar/c-1/erisim').data, {
        'izinler': {'OYUN': false},
      });

      final bad = _Server({'PUT /cocuklar/c-1/erisim': (_) => (400, {'kod': 'cocuk.izin_gecersiz'})});
      final e = await LiveChildManagementService(await bad.client()).updatePermissions('c-1', {'X': true});
      final error = (e as Failure).error;
      expect(error, isA<ValidationException>());
      expect(error.code, ChildProfileCodes.permissionInvalid);
    });

    test('PIN: PUT pin {pin} → 204; zayıf PIN 400 pin_gecersiz', () async {
      final server = _Server({
        'PUT /cocuklar/c-1/pin': (o) => (o.data as Map)['pin'] == '1234' ? (400, {'kod': 'cocuk.pin_gecersiz'}) : '',
      });
      final s = LiveChildManagementService(await server.client());
      expect(await s.setPin('c-1', '2580'), isA<Success<void>>());
      expect(server.calls.first.data, {'pin': '2580'});
      final weak = await s.setPin('c-1', '1234');
      expect((weak as Failure).error.code, ChildProfileCodes.pinInvalid);
    });

    test('başka velinin çocuğu: 404 cocuk.bulunamadi', () async {
      final r = await LiveChildManagementService(await _Server({}).client()).summary('c-x');
      final e = (r as Failure).error;
      expect(isChildNotFound(e), isTrue);
      expect(isChildNotFound(const NotFoundException(code: 'baska')), isFalse);
    });
  });

  group('mock sunucu', () {
    late Duration latency;
    setUp(() {
      latency = ApiConfig.mockLatency;
      ApiConfig.mockLatency = Duration.zero;
    });
    tearDown(() => ApiConfig.mockLatency = latency);

    Future<ChildManagementRepository> mockRepo(DateTime Function() clock) async {
      SharedPreferences.setMockInitialValues({});
      final client = DioClient(
        dio: Dio(BaseOptions(baseUrl: 'https://mock.test'))..interceptors.add(MockInterceptor()),
        cache: await CacheStore.create(),
      );
      return ChildManagementRepositoryImpl(ChildManagementService(client, mock: MockChildManagement(client, clock: clock)));
    }

    test('fixture\'lar okunur; HEDIYE kurumca kapalı; onay isteği ve cihazı düşürür; PIN bellekte tanımlanır', () async {
      var now = DateTime.utc(2026, 12, 22, 10);
      final repo = await mockRepo(() => now);
      final summary = (await repo.summary('chd-deniz')).dataOrNull!;
      expect(summary.name, 'Deniz');
      expect(summary.devices, hasLength(2));
      expect(summary.pendingSignOutRequests, 1);
      final access = (await repo.permissions('chd-deniz')).dataOrNull!;
      expect(access.of(ChildPermission.gift)!.institutionAllows, isFalse);
      expect(access.pinSet, isFalse);

      final requests = (await repo.signOutRequests('chd-deniz')).dataOrNull!;
      expect(requests.single.expiresAt, now.add(const Duration(minutes: 10)), reason: 'süre okunduğu andan');
      expect(await repo.approveSignOut('chd-deniz', requests.single.id), isA<Success<void>>());
      expect((await repo.signOutRequests('chd-deniz')).dataOrNull, isEmpty);
      expect((await repo.devices('chd-deniz')).dataOrNull!.map((d) => d.sessionId), ['mock-oturum-2']);
      final again = await repo.approveSignOut('chd-deniz', requests.single.id);
      expect((again as Failure).error.code, ChildProfileCodes.logoutRequestMissing);

      expect(await repo.removeDevice('chd-deniz', 'mock-oturum-2'), isA<Success<void>>());
      expect((await repo.summary('chd-deniz')).dataOrNull!.devices, isEmpty);

      final gift = await repo.updatePermissions('chd-deniz', {ChildPermission.gift: true});
      expect(gift.dataOrNull!.of(ChildPermission.gift)!.enabled, isFalse, reason: 'kurum kapattı');
      final game = await repo.updatePermissions('chd-deniz', {ChildPermission.game: false});
      expect(game.dataOrNull!.of(ChildPermission.game)!.enabled, isFalse);
      expect(game.dataOrNull!.lastChangedAt, now);

      final weak = await repo.setPin('chd-deniz', '1111');
      expect((weak as Failure).error.code, ChildProfileCodes.pinInvalid);
      expect(await repo.setPin('chd-deniz', '2580'), isA<Success<void>>());
      expect((await repo.permissions('chd-deniz')).dataOrNull!.pinSet, isTrue);

      now = now.add(const Duration(hours: 1));
      expect((await repo.summary('chd-ela')).dataOrNull!.name, 'Ela');
      expect((await repo.signOutRequests('chd-ela')).dataOrNull, isEmpty);
    });

    test('zayıf PIN kuralı', () {
      for (final pin in ['1111', '1234', '4321', '987654', '12', '1234567', '12a4']) {
        expect(MockChildManagement.isWeakPin(pin), isTrue, reason: pin);
      }
      for (final pin in ['2580', '1357', '102938']) {
        expect(MockChildManagement.isWeakPin(pin), isFalse, reason: pin);
      }
    });
  });
}
