import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/contact_change.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_contact_change_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `method path` → (durum, gövde) sırası; aynı yola birden çok yanıt sırayla verilir.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.routes);
  final Map<String, List<(int, Object?)>> routes;
  final calls = <String>[];
  final bodies = <Object?>[];
  final headers = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final key = '${o.method} ${o.uri.path}';
    calls.add(key);
    bodies.add(o.data);
    headers.add(o.headers);
    final queue = routes[key];
    final (status, json) = queue == null || queue.isEmpty ? (404, {'kod': 'test.yok'}) : (queue.length > 1 ? queue.removeAt(0) : queue.first);
    return ResponseBody.fromString(
      json == null ? '' : jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _profile = 'GET /api/v1/profil';
const _phone = 'POST /api/v1/auth/bursa-hesap/profil/telefon/degisim';
const _email = 'POST /api/v1/auth/bursa-hesap/profil/eposta/degisim';
const _emailDelete = 'DELETE /api/v1/auth/bursa-hesap/profil/eposta/degisim';
const _emailSubmit = 'POST /api/v1/auth/bursa-hesap/profil/eposta/degisim/tamamla';

Future<(LiveContactChangeService, _Adapter)> _service(Map<String, List<(int, Object?)>> routes, {List<String?>? tokens}) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _Adapter({
    _profile: [(200, <String, Object?>{})],
    ...routes,
  });
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))..httpClientAdapter = adapter;
  final client = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  final queue = [...?tokens];
  return (
    LiveContactChangeService(client, refreshToken: () async => queue.isEmpty ? 'rt-1' : (queue.length > 1 ? queue.removeAt(0) : queue.first)),
    adapter,
  );
}

void main() {
  test('telefon başlatma: önce oturumlu GET, sonra refresh token + Idempotency-Key ile POST; yanıt eşlenir', () async {
    final (svc, adapter) = await _service({
      _phone: [
        (200, {'eskiTalepId': 'e1', 'yeniTalepId': 'y1', 'eskiMaskeli': '0555***11', 'yeniMaskeli': '0532***22', 'yenidenGonderSaniye': 60, 'totpGerekli': true}),
      ],
    });
    final r = (await svc.startPhone('05321112222', key: 'anahtar-123')).dataOrNull!;
    expect(adapter.calls, [_profile, _phone]);
    expect(adapter.bodies.last, {'refreshToken': 'rt-1', 'yeniTelefon': '05321112222'});
    expect(adapter.headers.last['Idempotency-Key'], 'anahtar-123');
    expect((r.oldRequestId, r.newMasked, r.resendSeconds, r.totpRequired), ('e1', '0532***22', 60, true));
  });

  test('e-posta tamamlama: TOTP yalnız verilince gövdeye girer; bekleyen eşlenir', () async {
    final (svc, adapter) = await _service({
      _emailSubmit: [
        (200, {'maskeli': 'a***@x.com', 'sonGecerlilik': '2026-12-10T10:00:00Z', 'kalanDeneme': 5}),
      ],
    });
    final r = (await svc.submitEmail(requestId: 't1', code: '123456', newEmail: 'a@x.com', key: 'anahtar-123')).dataOrNull!;
    expect(adapter.bodies.last, {'refreshToken': 'rt-1', 'dogrulamaTalebiId': 't1', 'kod': '123456', 'yeniEposta': 'a@x.com'});
    expect((r.masked, r.remainingTries, r.expiresAt), ('a***@x.com', 5, DateTime.utc(2026, 12, 10, 10).toLocal()));
  });

  test('401 oturum.gecersiz → güncel refresh token ile bir kez yeniden denenir', () async {
    final (svc, adapter) = await _service(
      {
        _email: [
          (401, {'kod': 'oturum.gecersiz'}),
          (200, {'dogrulamaTalebiId': 't1', 'kanal': 'eposta', 'maskeliEposta': 'a***@x.com'}),
        ],
      },
      tokens: ['rt-eski', 'rt-yeni'],
    );
    final r = (await svc.startEmail(key: 'anahtar-123')).dataOrNull!;
    expect(adapter.calls, [_profile, _email, _profile, _email]);
    expect((adapter.bodies.last! as Map)['refreshToken'], 'rt-yeni');
    expect((r.channel, r.target), (EmailCodeChannel.email, 'a***@x.com'));
  });

  test('profil_degisim kodu AppException.code olarak gelir; oturum yoksa istek gitmez', () async {
    final (svc, _) = await _service({
      _email: [
        (422, {'kod': 'profil_degisim.scope_yetersiz'}),
      ],
    });
    final r = await svc.startEmail(key: 'anahtar-123');
    expect((r as Failure).error.code, 'profil_degisim.scope_yetersiz');

    final (none, adapter) = await _service({}, tokens: [null]);
    final c = await none.cancelEmail();
    expect((c as Failure).error, isA<UnauthorizedException>());
    expect(adapter.calls, isNot(contains(_emailDelete)));
  });

  test('bekleyen değişikliği iptal: DELETE gövdesinde refresh token', () async {
    final (svc, adapter) = await _service({
      _emailDelete: [(204, null)],
    });
    expect(await svc.cancelEmail(), isA<Success<void>>());
    expect(adapter.bodies.last, {'refreshToken': 'rt-1'});
  });
}
