import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DioException problem(int status, Map<String, dynamic> body, {Map<String, List<String>> headers = const {}}) {
    final req = RequestOptions(path: '/auth/bursa-hesap/cocuklar');
    return DioException(
      requestOptions: req,
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(requestOptions: req, statusCode: status, data: body, headers: Headers.fromMap(headers)),
    );
  }

  test('429: bekleme süresi ProblemDetails `tekrarDeneSaniye`den, yoksa Retry-After başlığından', () {
    final fromBody = AppException.fromDio(problem(429, {'title': 'Çok sık', 'kod': 'cocuk_ekleme.cok_sik', 'tekrarDeneSaniye': 42}));
    expect(fromBody, isA<RateLimitException>());
    expect((fromBody as RateLimitException).retryAfterSeconds, 42);
    expect(fromBody.code, 'cocuk_ekleme.cok_sik');

    final fromHeader = AppException.fromDio(
      problem(
        429,
        {'kod': 'otp.cok_sik_istek'},
        headers: {
          'retry-after': ['15'],
        },
      ),
    );
    expect((fromHeader as RateLimitException).retryAfterSeconds, 15);

    expect((AppException.fromDio(problem(429, {})) as RateLimitException).retryAfterSeconds, isNull);
  });

  test('400 alan hataları ve kod taşınır', () {
    final e = AppException.fromDio(
      problem(400, {
        'title': 'T.C. kimlik numarası geçersiz.',
        'kod': 'cocuk_ekleme.tc_gecersiz',
        'errors': {
          'tcKimlikNo': ['T.C. kimlik numarası geçersiz.'],
        },
      }),
    );
    expect(e, isA<ValidationException>());
    expect(e.code, 'cocuk_ekleme.tc_gecersiz');
    expect(e.fieldErrors['tcKimlikNo'], 'T.C. kimlik numarası geçersiz.');
  });
}
