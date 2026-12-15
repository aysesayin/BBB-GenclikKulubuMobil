import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> calls;
  late Completer<void> gate;

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    gate = Completer<void>();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) async {
            calls.add('${o.method} ${o.uri.path}?${o.uri.query}');
            await gate.future;
            h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: {'ad': 'Ayşe', 'yol': o.path}), true);
          },
        ),
      );
    return DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  }

  test('aynı anda aynı GET: tek istek, her çağıran kendi çözücüsüyle okur', () async {
    final c = await client();
    final a = c.get('/profil', parse: (d) => Json.map(d)['ad']);
    final b = c.get('/profil', parse: (d) => Json.map(d)['yol']);
    gate.complete();
    expect((await a).dataOrNull, 'Ayşe');
    expect((await b).dataOrNull, '/profil');
    expect(calls, hasLength(1));
  });

  test('yanıt gelince birleşme biter; farklı sorgu, iptal anahtarı ya da başlık ayrı istek', () async {
    final c = await client();
    gate.complete();
    await c.get('/profil', parse: Json.map);
    await c.get('/profil', parse: Json.map);
    expect(calls, hasLength(2), reason: 'önbellek değil: sıralı istekler ayrı');

    calls.clear();
    await Future.wait([
      c.get('/haberler', query: {'limit': 3}, parse: Json.map),
      c.get('/haberler', query: {'limit': 5}, parse: Json.map),
      c.get('/haberler', query: {'limit': 3}, parse: Json.map, cancelToken: CancelToken()),
      c.get('/haberler', query: {'limit': 3}, parse: Json.map, headers: {'X-Test': '1'}),
    ]);
    expect(calls, hasLength(4));
  });

  test('oturum / dil değişince süren isteğe yeni istek katılmaz', () async {
    final c = await client();
    final before = c.get('/profil', parse: Json.map);
    DioClient.forgetInFlight();
    final after = c.get('/profil', parse: Json.map);
    gate.complete();
    await Future.wait([before, after]);
    expect(calls, hasLength(2));
  });

  test('hata her çağırana ayrı döner', () async {
    SharedPreferences.setMockInitialValues({});
    var count = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            count++;
            h.reject(DioException(requestOptions: o, type: DioExceptionType.connectionError), true);
          },
        ),
      );
    final c = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
    final results = await Future.wait([c.get('/profil', parse: Json.map), c.get('/profil', parse: Json.map)]);
    expect(results.every((r) => r is Failure), isTrue);
    expect(count, 1);
  });
}
