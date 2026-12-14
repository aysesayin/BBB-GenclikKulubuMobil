import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_ops.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_account_extra_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `METHOD path` → (durum, gövde) sırası; gönderilen gövde baytları ve başlıklar saklanır.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.routes);
  final Map<String, List<(int, Object?)>> routes;
  final calls = <String>[];
  final queries = <Map<String, dynamic>>[];
  final headers = <Map<String, dynamic>>[];
  final bodies = <List<int>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    final key = '${o.method} ${o.uri.path}';
    calls.add(key);
    queries.add(o.uri.queryParameters);
    headers.add(o.headers);
    bodies.add(body == null ? const [] : [for (final chunk in await body.toList()) ...chunk]);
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
const _quals = '/api/v1/auth/bursa-hesap/nitelik-basvurulari';

Future<(LiveAccountExtraService, _Adapter)> _service(Map<String, List<(int, Object?)>> routes, {List<String>? tokens}) async {
  SharedPreferences.setMockInitialValues({});
  final adapter = _Adapter({
    _profile: [(200, <String, Object?>{})],
    ...routes,
  });
  final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))..httpClientAdapter = adapter;
  final client = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  final queue = [...?tokens];
  return (
    LiveAccountExtraService(
      client,
      refreshToken: () async => queue.isEmpty ? 'rt-1' : (queue.length > 1 ? queue.removeAt(0) : queue.first),
      readFile: (path) async => Uint8List.fromList(utf8.encode('icerik:$path')),
    ),
    adapter,
  );
}

void main() {
  test('karnem: puan, yetki, geçmiş ve kurallar eşlenir', () async {
    final (svc, _) = await _service({
      'GET /api/v1/karnem': [
        (200, {
          'vatandasId': 'v1',
          'oncelikPuani': 27.5,
          'gecikmeDakikasi': 2175,
          'yetki': 'GECIKMELI_BILDIRIM',
          'gecmis': [
            {'hareketId': 'h1', 'olayTipi': 'KATILIM_YOK', 'puanDegisimi': -5, 'islemSonrasiPuan': 27.5, 'aciklama': null, 'olusturmaAni': '2026-12-01T09:00:00'},
          ],
          'kurallar': {'katilimVar': 1, 'katilimYok': -5, 'donemTamamladi': 3, 'sifirDevamsizlikBonusu': 2, 'kayitBirakti': -10, 'hicGelmedi': -15, 'ustSinir': 100, 'gecikmeCarpani': 30, 'gecikmeliBildirimEsigi': 30, 'kisitliKayitEsigi': 15},
        }),
      ],
    });
    final card = (await svc.reportCard()).dataOrNull!;
    expect((card.score, card.delayMinutes, card.permission), (27.5, 2175, ReportCardPermission.delayedNotice));
    expect(card.history.single.event, 'KATILIM_YOK');
    expect(card.history.single.at, DateTime.utc(2026, 12, 1, 9));
    expect((card.rules!.max, card.rules!.restrictedThreshold), (100.0, 15.0));
  });

  test('nitelik listesi: önce oturumlu GET, refresh token X-Oturum-Token başlığında, çocuk sorguda', () async {
    final (svc, adapter) = await _service({
      'GET $_quals': [
        (200, {
          'nitelikler': [
            {'id': 'n1', 'tur': 'engelli', 'durum': 'beklemede', 'kaynak': 'belge', 'belgeSayisi': 2, 'olusmaZamani': '2026-12-02T10:00:00Z'},
          ],
          'basvurulabilirTurler': ['gazi'],
        }),
      ],
    });
    final list = (await svc.qualifications(childId: 'c1')).dataOrNull!;
    expect(adapter.calls, [_profile, 'GET $_quals']);
    expect(adapter.headers.last[LiveAccountExtraService.sessionHeader], 'rt-1');
    expect(adapter.queries.last, {'cocukId': 'c1'});
    expect(list.items.single.status, QualificationStatus.pending);
    expect(list.items.single.withdrawable, isTrue);
    expect(list.applicableTypes, ['gazi']);
  });

  test('401 oturum.gecersiz: güncel token ile bir kez tekrar', () async {
    final (svc, adapter) = await _service(
      {
        'GET $_quals': [
          (401, {'kod': 'oturum.gecersiz'}),
          (200, {'nitelikler': <Object>[], 'basvurulabilirTurler': <Object>[]}),
        ],
      },
      tokens: ['eski', 'yeni'],
    );
    final r = await svc.qualifications();
    expect(r, isA<Success<QualificationList>>());
    expect(adapter.calls, [_profile, 'GET $_quals', _profile, 'GET $_quals']);
    expect(adapter.headers.last[LiveAccountExtraService.sessionHeader], 'yeni');
  });

  test('başvuru: sabit sınırlı multipart, belge adları kanonik, Idempotency-Key', () async {
    final (svc, adapter) = await _service({
      'POST $_quals': [
        (201, {'id': 'n9', 'tur': 'sehit_yakini', 'durum': 'beklemede'}),
      ],
    });
    final r = await svc.applyQualification(
      type: 'sehit_yakini',
      detail: QualificationRules.detail(type: 'sehit_yakini', relationship: 'anne'),
      documents: const [
        QualificationDocument(path: '/a/kimlik.png', mime: 'image/png', sizeBytes: 10, name: 'kimlik.png'),
        QualificationDocument(path: '/a/rapor.jpg', mime: 'image/jpeg', sizeBytes: 10),
      ],
      key: 'anahtar-1234',
      childId: 'c1',
    );
    expect(r.dataOrNull, 'n9');
    final boundary = LiveAccountExtraService.boundaryFor('anahtar-1234');
    expect(boundary, 'gk-nitelik-anahtar1234');
    final h = adapter.headers.last;
    expect(h['Idempotency-Key'], 'anahtar-1234');
    expect(h[LiveAccountExtraService.sessionHeader], 'rt-1');
    expect(h[Headers.contentTypeHeader], 'multipart/form-data; boundary=$boundary');
    expect(adapter.queries.last, {'cocukId': 'c1'});
    final body = utf8.decode(adapter.bodies.last);
    expect(body, startsWith('--$boundary\r\nContent-Disposition: form-data; name="tur"\r\n\r\nsehit_yakini\r\n'));
    expect(body, contains('name="ayrinti"\r\n\r\n{"yakinlik":"anne"}\r\n'));
    expect(body, contains('name="acikRiza"\r\n\r\ntrue\r\n'));
    expect(body, contains('name="belgeler"; filename="belge-1.png"\r\nContent-Type: image/png\r\n\r\nicerik:/a/kimlik.png\r\n'));
    expect(body, contains('filename="belge-2.jpg"\r\nContent-Type: image/jpeg\r\n\r\nicerik:/a/rapor.jpg\r\n'));
    expect(body, isNot(contains('kimlik.png"')));
    expect(body, endsWith('--$boundary--\r\n'));
    expect(h[Headers.contentLengthHeader], '${adapter.bodies.last.length}');
  });

  test('geri çekme: DELETE /{id}?cocukId, X-Oturum-Token + Idempotency-Key; 409 hata olarak döner', () async {
    final (svc, adapter) = await _service({
      'DELETE $_quals/n1': [
        (204, null),
        (409, {'kod': 'nitelik_basvuru.geri_cekilemez'}),
      ],
    });
    expect(await svc.withdrawQualification('n1', key: 'k-geri-1', childId: 'c1'), isA<Success<void>>());
    expect(adapter.queries.last, {'cocukId': 'c1'});
    expect(adapter.headers.last['Idempotency-Key'], 'k-geri-1');
    expect(adapter.headers.last[LiveAccountExtraService.sessionHeader], 'rt-1');
    final again = await svc.withdrawQualification('n1', key: 'k-geri-2');
    expect((again as Failure).error, isA<ConflictException>().having((e) => e.code, 'code', 'nitelik_basvuru.geri_cekilemez'));
  });

  test('giriş bağlantıları: liste ve kaldırma', () async {
    final (svc, adapter) = await _service({
      'GET /api/v1/profil/giris-baglantilari': [
        (200, [
          {'id': 'g1', 'yontemTipi': 'GOOGLE_OAUTH', 'gorunenAd': 'a***@gmail.com', 'baglanmaTarihi': '2026-11-01T08:00:00Z', 'sonKullanim': '2026-12-01T08:00:00Z'},
        ]),
      ],
      'DELETE /api/v1/profil/giris-baglantilari/g1': [(204, null)],
    });
    final links = (await svc.loginLinks()).dataOrNull!;
    expect((links.single.method, links.single.displayName), ('GOOGLE_OAUTH', 'a***@gmail.com'));
    expect(await svc.removeLoginLink('g1'), isA<Success<void>>());
    expect(adapter.calls.last, 'DELETE /api/v1/profil/giris-baglantilari/g1');
  });

  test('işlem durumları: nitelikBasvurusu okunur, eski bool alanı da', () {
    expect(AccountOps.fromJson({'durumlar': {'nitelikBasvurusu': 'yenidenBaglan'}}).qualification, AccountOpState.reconnect);
    expect(AccountOps.fromJson({'nitelikBasvurusu': true}).qualification, AccountOpState.open);
    expect(AccountOps.fromJson(const {}).qualification, AccountOpState.soon);
  });

  test('ayrıntı kuralı: engelli oran, yakınlık, gazi boş', () {
    expect(QualificationRules.detail(type: 'engelli', disabilityRate: 40), {'engelOrani': '40'});
    expect(QualificationRules.detail(type: 'gazi_yakini', relationship: 'es'), {'yakinlik': 'es'});
    expect(QualificationRules.detail(type: 'gazi'), isEmpty);
    expect(QualificationRules.relationsOf('gazi_yakini'), isNot(contains('kardes')));
  });
}
