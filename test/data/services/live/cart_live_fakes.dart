import 'dart:async';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hata yanıtı: kısa bir ProblemDetails ya da [body] (sunucunun gerçek gövdesi).
class FakeStatus {
  const FakeStatus(this.code) : body = null;
  const FakeStatus.raw(this.code, Map<String, Object?> this.body);
  final int code;
  final Map<String, Object?>? body;
}

/// Sepet ve ödeme testlerinin sahte canlı API'si: `"YÖNTEM yol"` → gövde; kayda bağlı istekte (`kayitId` sorguda ya
/// da gövdede) önce `"YÖNTEM yol kayitId"` aranır ([paths] de böyle). Her yanıta [date] `Date` başlığı olarak
/// eklenir (null → yok).
class FakeLiveServer {
  FakeLiveServer(this.routes);
  final Map<String, FutureOr<Object?> Function()> routes;
  final calls = <RequestOptions>[];
  String? date;

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) async {
          calls.add(o);
          final route = routes[_key(o)] ?? routes['${o.method} ${o.path}'];
          final body = route == null ? const FakeStatus(404) : await route();
          final headers = Headers.fromMap({
            if (date case final d?) HttpHeaders.dateHeader: [d],
          });
          if (body is FakeStatus) {
            final data = body.body ?? {'title': 'yok', 'status': body.code, 'kod': 'yok'};
            final res = Response<Object?>(requestOptions: o, statusCode: body.code, headers: headers, data: data);
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, headers: headers, data: body), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<String> get paths => [for (final c in calls) _key(c)];

  static String _key(RequestOptions o) {
    final body = o.data;
    final id = o.queryParameters['kayitId'] ?? (body is Map ? body['kayitId'] : null);
    return id == null ? '${o.method} ${o.path}' : '${o.method} ${o.path} $id';
  }
}
