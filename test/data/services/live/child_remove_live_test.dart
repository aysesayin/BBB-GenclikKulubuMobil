import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/services/auth_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_profile_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuthService extends Mock implements AuthService {}

const _childId = '0193a0b1-2222-7000-8000-000000000002';

/// `CocukProfiliDto[]` (kaldırma sonrası kalan liste).
const _remaining = [
  {
    'id': '0193a0b1-2222-7000-8000-000000000003',
    'ebeveynId': '0193a0b1-1111-7000-8000-000000000001',
    'ad': 'Can',
    'soyad': 'Örnek',
    'dogumTarihi': '2019-03-10',
    'yas': 7,
    'profilKilitli': false,
    'devirYapildiMi': false,
    'olusturmaTarihi': '2026-09-01T08:05:00Z',
  },
];

/// Yol → (durum, gövde). İstekler `calls`, gövdeler ve başlıklar anahtarıyla saklanır.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.routes);
  final Map<String, (int, Object)> routes;
  final calls = <String>[];
  final bodies = <String, Object?>{};
  final headers = <String, Map<String, dynamic>>{};

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final key = '${o.method} ${o.uri.path}';
    calls.add(key);
    bodies[key] = o.data;
    headers[key] = o.headers;
    final (status, data) = routes[key] ?? (404, {'kod': 'test.yok'});
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<(LiveProfileService, _Adapter)> _service(Map<String, (int, Object)> routes, {String? refreshToken = 'rt-1'}) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _Adapter(routes);
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))..httpClientAdapter = adapter;
  final client = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  return (LiveProfileService(client, authService: _MockAuthService(), refreshToken: () async => refreshToken), adapter);
}

void main() {
  const listPath = 'GET /api/v1/profil/cocuklar';
  const deletePath = 'DELETE /api/v1/auth/bursa-hesap/cocuklar/$_childId';

  test('removeChild → önce GET profil/cocuklar, sonra DELETE {refreshToken} + Idempotency-Key; kalan liste döner', () async {
    final (svc, adapter) = await _service({listPath: (200, const <Object>[]), deletePath: (200, _remaining)});
    final r = await svc.removeChild(id: _childId, idempotencyKey: 'anahtar-123');
    expect(adapter.calls, [listPath, deletePath]);
    expect(adapter.bodies[deletePath], {'refreshToken': 'rt-1'});
    expect(adapter.headers[deletePath]!['Idempotency-Key'], 'anahtar-123');
    final kids = r.dataOrNull!;
    expect(kids.map((c) => c.displayName), ['Can Ö.']);
  });

  test('removeChild: oturum jetonu yoksa DELETE gitmez', () async {
    final (svc, adapter) = await _service({listPath: (200, const <Object>[])}, refreshToken: null);
    final r = await svc.removeChild(id: _childId, idempotencyKey: 'anahtar-123');
    expect((r as Failure).error, isA<UnauthorizedException>());
    expect(adapter.calls, [listPath]);
  });

  test('removeChild: sunucu hataları kodlarıyla döner', () async {
    Future<AppException> failWith(int status, String code) async {
      final (svc, _) = await _service({
        listPath: (200, const <Object>[]),
        deletePath: (status, {'title': 'x', 'status': status, 'kod': code}),
      });
      return ((await svc.removeChild(id: _childId, idempotencyKey: 'anahtar-123')) as Failure).error;
    }

    expect(
      await failWith(409, 'cocuk_kaldirma.acik_kayit_var'),
      isA<ConflictException>().having((e) => e.code, 'code', 'cocuk_kaldirma.acik_kayit_var'),
    );
    expect((await failWith(422, 'cocuk_kaldirma.scope_yetersiz')).code, 'cocuk_kaldirma.scope_yetersiz');
    expect(await failWith(429, 'cocuk_kaldirma.cok_sik'), isA<RateLimitException>());
    expect((await failWith(503, 'cocuk_kaldirma.kapali')).code, 'cocuk_kaldirma.kapali');
  });
}
