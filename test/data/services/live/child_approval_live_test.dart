import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_approval.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/services/auth_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_profile_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/profile_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuthService extends Mock implements AuthService {}

const _requestId = '0193a0b1-3333-7000-8000-000000000009';
const _base = '/api/v1/auth/bursa-hesap/cocuklar';
const _listPath = 'GET /api/v1/profil/cocuklar';

/// `CocukOnayIstegiDto` (bekliyor; kod SMS ile gitti).
const _pending = {
  'id': _requestId,
  'durum': 'bekliyor',
  'veliMaskeliAd': 'Ay** Yı****',
  'telefonSonu': '42',
  'kodKanali': 'sms',
  'sonGecerlilik': '2026-12-15T09:00:00+00:00',
  'kodGonderildi': true,
  'yenidenGonderSaniye': 90,
  'profilId': null,
  'cocuklar': null,
};

/// Onaylandı: liste sunucuda eşitlenmiş gelir.
final _approved = <String, Object?>{
  ..._pending,
  'durum': 'onaylandi',
  'kodGonderildi': null,
  'yenidenGonderSaniye': null,
  'profilId': '0193a0b1-2222-7000-8000-000000000003',
  'cocuklar': [
    {
      'id': '0193a0b1-2222-7000-8000-000000000003',
      'ad': 'Can',
      'soyad': 'Örnek',
      'dogumTarihi': '2019-03-10',
      'yas': 7,
    },
  ],
};

/// Yol → (durum, gövde). `''` gövde → 204 (içerik yok). İstekler, gövdeler ve başlıklar anahtarıyla saklanır.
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
    if (data == '') return ResponseBody.fromString('', 204);
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (status == 429) 'retry-after': ['30'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<(LiveProfileService, _Adapter)> _service(Map<String, (int, Object)> routes, {String? refreshToken = 'rt-1'}) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _Adapter({_listPath: (200, const <Object>[]), ...routes});
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))..httpClientAdapter = adapter;
  final client = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  return (LiveProfileService(client, authService: _MockAuthService(), refreshToken: () async => refreshToken), adapter);
}

AppException _error(ApiResult<Object?> r) => (r as Failure).error;

void main() {
  const requestPath = 'POST $_base/onay-istegi';
  const statusPath = 'POST $_base/onay-istegi/$_requestId/durum';
  const resendPath = 'POST $_base/onay-istegi/$_requestId/kod-gonder';
  const codePath = 'POST $_base/onay-istegi/$_requestId/kod';
  const cancelPath = 'DELETE $_base/onay-istegi/$_requestId';
  const incomingPath = 'POST $_base/onay-istekleri';
  const approvePath = 'POST $_base/onay-istekleri/$_requestId/onayla';
  const rejectPath = 'POST $_base/onay-istekleri/$_requestId/reddet';

  group('Veli onayı — isteyen', () {
    test('addChild 409 veli_onayi_gerekli → ConflictException; `veliler` ekinden seçilebilir veliler', () async {
      final (svc, _) = await _service({
        'POST $_base': (
          409,
          {
            'title': 'Bu çocuk başka bir veliye bağlı.',
            'status': 409,
            'kod': 'cocuk_ekleme.veli_onayi_gerekli',
            'veliler': [
              {'secimKimligi': 'sec-1', 'maskeliAd': 'Ay** Yı****', 'telefonSonu': '42', 'kodKanali': 'sms'},
              {'secimKimligi': 'sec-2', 'maskeliAd': null, 'telefonSonu': null, 'kodKanali': null},
              {'maskeliAd': 'Seçimsiz'},
            ],
          },
        ),
      });
      final e = _error(await svc.addChild(tckn: '10000000146', birthDate: DateTime(2019, 3, 10), idempotencyKey: 'anahtar-1'));
      expect(e, isA<ConflictException>().having((e) => e.code, 'code', ChildApprovalCodes.needed));
      final parents = ChildApprovalParent.listFrom(e.extras[ChildApprovalCodes.parentsExtra]);
      expect(parents.map((p) => p.selectionId), ['sec-1', 'sec-2']);
      expect(parents.first.maskedName, 'Ay** Yı****');
      expect(parents.first.phoneEnding, '42');
      expect(parents.first.codeChannel, 'sms');
      expect(parents.last.codeChannel, isNull);
      expect(ChildApprovalParent.listFrom(null), isEmpty);
    });

    test('requestChildApproval → önce GET profil/cocuklar, sonra POST onay-istegi {refreshToken, secimKimligi} + Idempotency-Key', () async {
      final (svc, adapter) = await _service({requestPath: (201, _pending)});
      final r = await svc.requestChildApproval(selectionId: 'sec-1', idempotencyKey: 'anahtar-123');
      expect(adapter.calls, [_listPath, requestPath]);
      expect(adapter.bodies[requestPath], {'refreshToken': 'rt-1', 'secimKimligi': 'sec-1'});
      expect(adapter.headers[requestPath]!['Idempotency-Key'], 'anahtar-123');
      final req = r.dataOrNull!;
      expect(req.id, _requestId);
      expect(req.status, ChildApprovalStatus.pending);
      expect(req.parentMaskedName, 'Ay** Yı****');
      expect(req.codeChannel, 'sms');
      expect(req.codeSent, isTrue);
      expect(req.resendSeconds, 90);
      expect(req.expiresAt, DateTime.utc(2026, 12, 15, 9).toLocal());
      expect(req.children, isNull);
      expect(req.added, isNull);
    });

    test('oturum jetonu yoksa istek gitmez', () async {
      final (svc, adapter) = await _service({}, refreshToken: null);
      expect(_error(await svc.requestChildApproval(selectionId: 'sec-1', idempotencyKey: 'k')), isA<UnauthorizedException>());
      expect(_error(await svc.incomingChildApprovals()), isA<UnauthorizedException>());
      expect(adapter.calls, [_listPath, _listPath]);
    });

    test('durum: onaylandıysa eşitlenmiş liste ve eklenen çocuk; süre bildirilmezse 60 sn', () async {
      final (svc, adapter) = await _service({statusPath: (200, _approved)});
      final req = (await svc.childApprovalStatus(_requestId)).dataOrNull!;
      expect(adapter.calls, [_listPath, statusPath]);
      expect(adapter.bodies[statusPath], {'refreshToken': 'rt-1'});
      expect(req.status, ChildApprovalStatus.approved);
      expect(req.children!.map((c) => c.displayName), ['Can Ö.']);
      expect(req.added?.displayName, 'Can Ö.');
      expect(req.resendSeconds, ChildApprovalRequest.defaultResendSeconds);
      expect(ProfileMappers.approvalStatus('reddedildi'), ChildApprovalStatus.rejected);
      expect(ProfileMappers.approvalStatus('suresi_doldu'), ChildApprovalStatus.expired);
      expect(ProfileMappers.approvalStatus('iptal'), ChildApprovalStatus.cancelled);
      expect(ProfileMappers.approvalStatus('bilinmiyor'), ChildApprovalStatus.pending);
    });

    test('kod: {refreshToken, kod}; hatalı kodda `kalanDeneme` eki taşınır', () async {
      final (svc, adapter) = await _service({
        codePath: (400, {'title': 'Onay kodu hatalı.', 'status': 400, 'kod': 'cocuk_ekleme.kod_gecersiz', 'kalanDeneme': 2}),
      });
      final e = _error(await svc.submitChildApprovalCode(_requestId, '123456'));
      expect(adapter.bodies[codePath], {'refreshToken': 'rt-1', 'kod': '123456'});
      expect(e, isA<ValidationException>().having((e) => e.code, 'code', ChildApprovalCodes.codeInvalid));
      expect(e.extras[ChildApprovalCodes.remainingTriesExtra], 2);
    });

    test('kod yeniden gönderilir; 429 `tekrarDeneSaniye` süreyi taşır', () async {
      final (ok, adapter) = await _service({resendPath: (200, {'kodKanali': 'sms', 'yenidenGonderSaniye': 120})});
      final sent = (await ok.resendChildApprovalCode(_requestId)).dataOrNull!;
      expect(adapter.bodies[resendPath], {'refreshToken': 'rt-1'});
      expect(sent.codeChannel, 'sms');
      expect(sent.resendSeconds, 120);

      final (limited, _) = await _service({
        resendPath: (429, {'title': 'Çok sık', 'status': 429, 'kod': 'cocuk_ekleme.cok_sik', 'tekrarDeneSaniye': 45}),
      });
      expect(
        _error(await limited.resendChildApprovalCode(_requestId)),
        isA<RateLimitException>().having((e) => e.retryAfterSeconds, 'retryAfterSeconds', 45),
      );
    });

    test('iptal → DELETE onay-istegi/{id} {refreshToken} (204)', () async {
      final (svc, adapter) = await _service({cancelPath: (204, '')});
      final r = await svc.cancelChildApproval(_requestId);
      expect(r, isA<Success<void>>());
      expect(adapter.calls, [_listPath, cancelPath]);
      expect(adapter.bodies[cancelPath], {'refreshToken': 'rt-1'});
    });
  });

  group('Veli onayı — gelen istekler', () {
    test('liste → maskeli isteyen, kısaltılmış çocuk adı, son geçerlilik', () async {
      final (svc, adapter) = await _service({
        incomingPath: (
          200,
          [
            {
              'id': _requestId,
              'isteyenMaskeliAd': 'Me*** Ka**',
              'cocukKullaniciId': '0193a0b1-4444-7000-8000-000000000001',
              'cocukAd': 'Deniz',
              'cocukSoyad': 'Sarı',
              'olusmaZamani': '2026-12-14T08:00:00+00:00',
              'sonGecerlilik': '2026-12-15T08:00:00+00:00',
            },
          ],
        ),
      });
      final items = (await svc.incomingChildApprovals()).dataOrNull!;
      expect(adapter.calls, [_listPath, incomingPath]);
      expect(adapter.bodies[incomingPath], {'refreshToken': 'rt-1'});
      expect(items.single.id, _requestId);
      expect(items.single.requesterMaskedName, 'Me*** Ka**');
      expect(items.single.childName, 'Deniz S.');
      expect(items.single.expiresAt, DateTime.utc(2026, 12, 15, 8).toLocal());
    });

    test('onayla / reddet → POST …/onayla | …/reddet {refreshToken} (204); kapanmış istek 409', () async {
      final (svc, adapter) = await _service({
        approvePath: (204, ''),
        rejectPath: (409, {'title': 'Kapalı', 'status': 409, 'kod': 'cocuk_ekleme.istek_kapali'}),
      });
      expect(await svc.decideChildApproval(_requestId, approve: true), isA<Success<void>>());
      expect(adapter.bodies[approvePath], {'refreshToken': 'rt-1'});
      expect(
        _error(await svc.decideChildApproval(_requestId, approve: false)),
        isA<ConflictException>().having((e) => e.code, 'code', ChildApprovalCodes.closed),
      );
      expect(adapter.calls, [_listPath, approvePath, _listPath, rejectPath]);
    });
  });

  group('Kullanıcı kodu (ortak karar 0056)', () {
    test('VatandasDto.kullaniciKodu → userCode; gösterim ve kopya biçimi ABCD-EFGH', () {
      final u = ProfileMappers.userProfile({'id': 'v1', 'ad': 'Deniz', 'soyad': 'Sarı', 'kullaniciKodu': 'K7M2P9QX'});
      expect(u.userCode, 'K7M2P9QX');
      expect(u.displayUserCode, 'K7M2-P9QX');
    });

    test('kod yoksa ya da boşsa null (satır çizilmez); biçimi tutmayan değer olduğu gibi kalır', () {
      expect(ProfileMappers.userProfile({'id': 'v1', 'ad': 'A', 'soyad': 'B'}).displayUserCode, isNull);
      expect(ProfileMappers.userProfile({'id': 'v1', 'ad': 'A', 'soyad': 'B', 'kullaniciKodu': '  '}).userCode, isNull);
      expect(UserProfile.formatUserCode('ABC'), 'ABC');
      expect(const UserProfile(id: 'v1', firstName: 'A', lastName: 'B').displayUserCode, isNull);
    });
  });
}
