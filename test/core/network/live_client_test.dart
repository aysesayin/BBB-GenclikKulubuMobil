import 'dart:async';
import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı API: zarfsız gövde, ProblemDetails hataları, `SayfaliSonuc` sayfalama.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<DioClient> client(Map<String, Object?> Function(RequestOptions o) respond, {int status = 200}) async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          final body = respond(o);
          final res = Response<Object?>(requestOptions: o, statusCode: status, data: body);
          if (status >= 400) {
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(res, true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  test('çıkıştan önce giden isteğin çıkıştan sonra gelen yanıtı saklanmaz', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final answer = Completer<void>();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
      if (o.path == '/profil') await answer.future;
      h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: {'ad': o.path}), true);
    }));
    final c = DioClient(dio: dio, cache: cache, envelope: false);
    final late = c.get('/profil', parse: Json.map, cacheKey: 'profil');
    await cache.clearApiCache();
    answer.complete();
    expect(await late, isA<Success<Map<String, dynamic>>>());
    await c.get('/haberler', parse: Json.map, cacheKey: 'haberler');
    await pumpEventQueue();
    expect(c.cached('profil', parse: Json.map), isNull);
    expect(c.cached('haberler', parse: Json.map), isNotNull);
  });

  test('zarfsız gövde doğrudan veridir', () async {
    final c = await client((_) => {'id': 'x', 'ad': 'Tenis'});
    final r = await c.get('/spor-dallari', parse: Json.map);
    final s = r as Success<Map<String, dynamic>>;
    expect(s.data['ad'], 'Tenis');
    expect(s.meta, isNull);
  });

  test('SayfaliSonuc → PageMeta ve Json.list kayitlar', () async {
    final c = await client(
      (_) => {
        'kayitlar': [
          {'id': '1'},
          {'id': '2'},
        ],
        'sayfa': 2,
        'boyut': 2,
        'toplamKayit': 7,
        'toplamSayfa': 4,
      },
    );
    final r = await c.get('/programlar', query: {'sayfa': 2, 'boyut': 2}, parse: (d) => Json.list(d, (j) => j['id'] as String));
    final s = r as Success<List<String>>;
    expect(s.data, ['1', '2']);
    expect(s.meta!.page, 2);
    expect(s.meta!.total, 7);
    expect(s.meta!.hasMore, isTrue);
  });

  test('ProblemDetails → ValidationException(code, fieldErrors)', () async {
    final c = await client(
      (_) => {
        'type': 'https://hata/kayit.dogrulama',
        'title': 'Doğrulama hatası',
        'status': 400,
        'kod': 'kayit.dogrulama',
        'errors': {
          'telefon': ['Geçersiz numara'],
        },
      },
      status: 400,
    );
    final r = await c.post('/x', body: const {}, parse: Json.ignore);
    final e = (r as Failure).error;
    expect(e, isA<ValidationException>());
    expect(e.serverMessage, 'Doğrulama hatası');
    expect(e.code, 'kayit.dogrulama');
    expect(e.fieldErrors['telefon'], 'Geçersiz numara');
  });

  test('ProblemDetails 409 → ConflictException(code)', () async {
    final c = await client((_) => {'title': 'Telefon başka hesapta', 'status': 409, 'kod': 'merkezi_kimlik.telefon_cakisma'}, status: 409);
    final r = await c.post('/auth/bursa-hesap/callback', body: const {}, parse: Json.ignore);
    final e = (r as Failure).error;
    expect(e, isA<ConflictException>());
    expect(e.code, 'merkezi_kimlik.telefon_cakisma');
  });

  test('PageMeta.fromLive sayfalı değilse null', () {
    expect(PageMeta.fromLive(jsonDecode('{"id":"a"}') as Map<String, dynamic>), isNull);
    expect(PageMeta.fromLive({'kayitlar': <Object>[], 'toplamKayit': 0})!.total, 0);
  });
}
