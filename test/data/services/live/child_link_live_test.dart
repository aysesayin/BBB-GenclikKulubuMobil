import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/live_token_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_link.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_child_link_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_device_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/child_link_mapper.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı uç yolları ve gövdeleri (sözleşme `mobil-cocuk-profili.md` §3, backend `CocukProfiliController`).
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
          final body = route == null ? (404, {'kod': 'cocuk.aydinlatma_yok'}) : route(o);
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

const _tokens = {
  'accessToken': 'a-cocuk',
  'accessTokenBitis': '2026-12-21T10:15:00Z',
  'refreshToken': 'r-cocuk',
  'refreshTokenBitis': '2027-01-20T10:00:00Z',
  'oturumId': 'o-1',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('aydınlatma metni: GET onay-metinleri/cocuk-profili; 404 olduğu gibi döner', () async {
    final server = _Server({
      'GET /onay-metinleri/cocuk-profili': (_) => {
        'id': 'm-1',
        'tip': 'COCUK_PROFILI',
        'surum': 3,
        'baslik': 'Başlık',
        'icerik': 'Metin',
        'yayinTarihi': '2026-12-01T09:00:00Z',
      },
    });
    final r = await LiveChildLinkService(await server.client()).consentText();
    final text = r.dataOrNull!;
    expect((text.id, text.version, text.title, text.body), ('m-1', 3, 'Başlık', 'Metin'));

    final missing = await LiveChildLinkService(await _Server({}).client()).consentText();
    expect((missing as Failure).error, isA<NotFoundException>());
  });

  test('bağlama kodu: POST cocuklar/{id}/baglama-kodu {veliBeyani, onayMetniId}', () async {
    final server = _Server({
      'POST /cocuklar/c-1/baglama-kodu': (_) => {
        'kod': '482913',
        'baglamaId': '0193d000-0000-7000-8000-0000000ada01',
        'qrYuku': 'gkcocuk:1:0193d0000000700080000000000ada01:482913',
        'sonGecerlilik': '2026-12-21T10:05:00Z',
      },
    });
    final r = await LiveChildLinkService(await server.client()).createLinkCode(childId: 'c-1', consentTextId: 'm-1');
    expect(server.one('POST', '/cocuklar/c-1/baglama-kodu').data, {'veliBeyani': true, 'onayMetniId': 'm-1'});
    expect(r.dataOrNull!.code, '482913');
    expect(r.dataOrNull!.expiresAt, DateTime.utc(2026, 12, 21, 10, 5));
  });

  test('bagla: elle yalnız kod, QR ile baglamaId; token yanıtı', () async {
    final server = _Server({'POST /cocuk-oturumu/bagla': (_) => _tokens});
    final svc = LiveChildLinkService(await server.client());
    final r = await svc.link(code: '482913', deviceType: 'ANDROID', deviceName: 'Android cihaz');
    expect(server.calls.single.data, {'kod': '482913', 'cihazTipi': 'ANDROID', 'cihazAdi': 'Android cihaz'});
    expect(server.calls.single.headers.containsKey('Authorization'), isFalse);
    final t = r.dataOrNull!;
    expect((t.accessToken, t.refreshToken, t.sessionId), ('a-cocuk', 'r-cocuk', 'o-1'));
    expect(t.accessExpiry, DateTime.utc(2026, 12, 21, 10, 15));

    await svc.link(code: '482913', linkId: '0193d000-0000-7000-8000-0000000ada01', deviceType: 'IOS', deviceName: 'iOS cihaz');
    expect(server.calls.last.data, {
      'kod': '482913',
      'baglamaId': '0193d000-0000-7000-8000-0000000ada01',
      'cihazTipi': 'IOS',
      'cihazAdi': 'iOS cihaz',
    });
  });

  test('bagla 409 cihaz_siniri: sınır ve cihaz satırları eklerden okunur', () async {
    final server = _Server({
      'POST /cocuk-oturumu/bagla': (_) => (
        409,
        {
          'kod': 'cocuk.cihaz_siniri',
          'cihazSiniri': 3,
          'cihazlar': [
            {'oturumId': 'o-1', 'cihazTipi': 'ANDROID', 'cihazAdi': 'Redmi', 'baglamaYolu': 'KOD', 'baglanmaAni': '2026-11-01T10:00:00Z', 'sonKullanim': '2026-12-01T10:00:00Z'},
            {'oturumId': 'o-2', 'cihazTipi': 'WEB', 'cihazAdi': null, 'sonKullanim': '2026-12-20T10:00:00Z'},
            'bozuk',
          ],
        },
      ),
    });
    final r = await LiveChildLinkService(await server.client()).link(code: '482913', deviceType: 'ANDROID', deviceName: 'x');
    final error = (r as Failure).error;
    expect(error, isA<ConflictException>());
    final limit = ChildLinkMapper.deviceLimit(error);
    expect(limit.limit, 3);
    expect(limit.devices.map((d) => d.deviceName), ['Redmi', null]);
    final now = DateTime.utc(2026, 12, 21);
    expect(limit.devices.map((d) => d.isStale(now)), [true, false]);
  });

  test('ata: POST cocuk-oturumu/ata {cocukId, refreshToken, cihazAdi: null, veliBeyani, onayMetniId}', () async {
    final server = _Server({'POST /cocuk-oturumu/ata': (_) => _tokens});
    final r = await LiveChildLinkService(await server.client()).assign(childId: 'c-1', refreshToken: 'r-veli', consentTextId: 'm-1');
    expect(server.calls.single.data, {'cocukId': 'c-1', 'refreshToken': 'r-veli', 'cihazAdi': null, 'veliBeyani': true, 'onayMetniId': 'm-1'});
    expect(r.dataOrNull, isA<ChildSessionTokens>());
  });

  test('push kaydı: verilen refresh token X-Mevcut-Refresh-Token başlığına yazılır', () async {
    final server = _Server({'POST /cihazlar/token': (_) => ''});
    final svc = LiveDeviceService(await server.client());
    await svc.registerToken(platform: 'ANDROID', token: 'fcm-1', appVersion: '1.0.0', currentRefreshToken: 'r-cocuk');
    expect(server.calls.last.headers[LiveTokenInterceptor.currentRefreshHeader], 'r-cocuk');
    expect(server.calls.last.data, {'platform': 'ANDROID', 'token': 'fcm-1', 'uygulamaSurumu': '1.0.0'});
    await svc.registerToken(platform: 'ANDROID', token: 'fcm-1', appVersion: '1.0.0');
    expect(server.calls.last.headers[LiveTokenInterceptor.currentRefreshHeader], '', reason: 'gönderim anında önleyici yazar');
  });
}
