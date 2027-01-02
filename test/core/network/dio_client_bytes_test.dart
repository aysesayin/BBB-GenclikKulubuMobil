import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/logging_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final List<int> body;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? b, Future<void>? cancel) async =>
      ResponseBody.fromBytes(body, status, headers: {
        Headers.contentTypeHeader: [status == 200 ? 'application/pdf' : 'application/problem+json'],
      });

  @override
  void close({bool force = false}) {}
}

Future<ApiResult<Uint8List>> _get(int status, List<int> body) async {
  SharedPreferences.setMockInitialValues({});
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'))..httpClientAdapter = _Adapter(status, body);
  return DioClient(dio: dio, cache: await CacheStore.create(), envelope: false).getBytes('/faturalarim/1/pdf');
}

void main() {
  test('getBytes: dosya olduğu gibi döner', () async {
    expect((await _get(200, [37, 80, 68, 70, 255])).dataOrNull, [37, 80, 68, 70, 255]);
  });

  test('getBytes: bayt gelen hata gövdesinden kod okunur; JSON olmayan gövde tipli hataya düşer', () async {
    final r = await _get(422, utf8.encode(jsonEncode({'kod': 'efatura.pdf_hazir_degil', 'title': 'Hazır değil'})));
    final e = (r as Failure).error;
    expect(e, isA<ValidationException>());
    expect((e.code, e.serverMessage), ('efatura.pdf_hazir_degil', 'Hazır değil'));
    expect(((await _get(404, [255, 254])) as Failure).error, isA<NotFoundException>());
  });

  test('günlükte fatura adresi maskelenir', () {
    expect(
      LoggingInterceptor.mask({'refreshToken': 'rt', 'il': 'Bursa', 'ilce': 'Nilüfer', 'adres': 'Örnek Mah.'}),
      {'refreshToken': '***', 'il': '***', 'ilce': '***', 'adres': '***'},
    );
  });
}
