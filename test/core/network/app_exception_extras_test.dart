import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DioException problem(int status, Map<String, dynamic> body) {
    final req = RequestOptions(path: '/auth/bursa-hesap/profil/telefon/degisim/tamamla');
    return DioException(
      requestOptions: req,
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(requestOptions: req, statusCode: status, data: body),
    );
  }

  test('ProblemDetails uzantı alanları extras ile taşınır; standart alanlar girmez', () {
    final e = AppException.fromDio(
      problem(400, {
        'type': 'https://ornek/hatalar/profil_degisim.kod_gecersiz',
        'title': 'Kod hatalı.',
        'status': 400,
        'kod': 'profil_degisim.kod_gecersiz',
        'correlationId': 'abc',
        'kalanDeneme': 2,
        'hataliKodlar': ['eski'],
      }),
    );
    expect(e, isA<ValidationException>());
    expect(e.code, 'profil_degisim.kod_gecersiz');
    expect(e.serverMessage, 'Kod hatalı.');
    expect(e.extras, {
      'kalanDeneme': 2,
      'hataliKodlar': ['eski'],
    });
  });

  test('403 beklemede: bekleme bitişi extras içinde', () {
    final e = AppException.fromDio(
      problem(403, {'title': 'Bekleme süresi', 'kod': 'profil_degisim.beklemede', 'beklemeBitis': '2026-12-08T10:00:00.0000000+00:00'}),
    );
    expect(e, isA<ForbiddenException>());
    expect(e.extras['beklemeBitis'], '2026-12-08T10:00:00.0000000+00:00');
  });

  test('hız sınırı gövdesi {kod, mesaj}: mesaj sunucu mesajı olur, extras boş', () {
    final e = AppException.fromDio(problem(429, {'kod': 'rate_limit.asildi', 'mesaj': 'Çok fazla istek.'}));
    expect(e, isA<RateLimitException>());
    expect(e.serverMessage, 'Çok fazla istek.');
    expect(e.code, 'rate_limit.asildi');
    expect(e.extras, isEmpty);
  });

  test('gövde yoksa ya da metin değilse extras boş, kod null', () {
    expect(AppException.fromDio(problem(500, {})).extras, isEmpty);
    final odd = AppException.fromDio(problem(422, {'kod': 7, 'title': 3}));
    expect(odd.code, isNull);
    expect(odd.serverMessage, isNull);
  });
}
