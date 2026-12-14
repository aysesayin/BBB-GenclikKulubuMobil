import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_application_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_document_uploader.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<RequestOptions> calls;

  Future<LiveApplicationService> service(
    Map<(String, String), Object?> routes, {
    int status = 200,
    LiveDocumentUploader Function(DioClient live)? uploader,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    calls = [];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final body = routes[(o.method, o.path)];
          if (body case (final int code, final String kod)) {
            final res = Response<Object?>(requestOptions: o, statusCode: code, data: {'title': 'Hata', 'status': code, 'kod': kod});
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : status, data: body), true);
        },
      ),
    );
    final live = DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
    return LiveApplicationService(live, uploader: uploader?.call(live));
  }

  test('katılımlar, kalan hak (çocuk), onaylar eşlenir', () async {
    final s = await service({
      ('GET', '/kayitlarim/k1/katilimlarim'): [
        {'dersId': 'd1', 'dersTarihi': '2026-12-01', 'baslangicSaati': '10:00:00', 'durum': 'KATILMADI', 'telafiTalepEdilebilir': true},
        {'dersId': 'd2', 'dersTarihi': '2026-12-03', 'baslangicSaati': '10:00:00', 'durum': 'GEC_GELDI', 'telafiTalepEdilebilir': false},
      ],
      ('GET', '/kayitlarim/kalan-hak/p1'): [
        {'kuralId': 'r', 'kuralAdi': 'Aylık giriş', 'limitMetni': 'Ayda 8', 'kullanilanHak': 3, 'toplamHak': 8, 'kalanHak': 5},
      ],
      ('GET', '/kayitlarim/k1/onaylar'): [
        {'maddeId': 'm', 'baslik': 'KVKK', 'icerik': 'Metin', 'metinHash': 'h', 'kabulAni': '2026-11-30T09:00:00Z'},
      ],
    });
    final a = (await s.attendance('k1')).dataOrNull!;
    expect(a.map((x) => (x.lessonId, x.status, x.time, x.makeUpAllowed)), [
      ('d1', AttendanceStatus.absent, '10:00', true),
      ('d2', AttendanceStatus.late, '10:00', false),
    ]);
    final q = (await s.remainingQuota('p1', childId: 'c1')).dataOrNull!.single;
    expect((q.name, q.remaining, q.total), ('Aylık giriş', 5, 8));
    expect(calls.last.queryParameters, {'cocukId': 'c1'});
    expect((await s.consents('k1')).dataOrNull!.single.title, 'KVKK');
  });

  test('telafi talebi gövdesi; basarili:false → ValidationException sunucu mesajıyla; iptal', () async {
    final s = await service({
      ('POST', '/telafi/talep'): {'basarili': false, 'hataKodu': 'telafi.sure_doldu', 'mesaj': 'Süre doldu.'},
      ('POST', '/telafi/t1/iptal'): '',
      ('GET', '/telafi/taleplerim'): [
        {'id': 't1', 'kayitId': 'k1', 'kacirilanDersId': 'd1', 'gerekceTipi': 'MAZERET', 'durum': 'ONAY_BEKLIYOR', 'talepTarihi': '2026-12-02T08:00:00Z'},
      ],
    });
    final r = await s.requestMakeUp('k1', lessonId: 'd1', reason: MakeUpReason.report, note: ' ateş ');
    expect(calls.last.data, {'kayitId': 'k1', 'kacirilanDersId': 'd1', 'gerekceTipi': 'RAPOR', 'aciklama': 'ateş'});
    final e = (r as Failure).error;
    expect(e, isA<ValidationException>());
    expect((e.code, e.serverMessage), ('telafi.sure_doldu', 'Süre doldu.'));
    final m = (await s.makeUpRequests()).dataOrNull!.single;
    expect((m.status, m.cancellable), (RequestStatus.pending, true));
    expect(await s.cancelMakeUp('t1'), isA<Success<void>>());
  });

  test('iptal talebi: belge önce IPTAL_TALEBI olarak yüklenir, gövde açıklama + belgeId; geri çekme; mevcut talep 409', () async {
    final up = _FakeUploader();
    final s = await service({
      ('POST', '/kayitlarim/k1/iptal-talebi'): {
        'id': 'it1', 'durum': 'BEKLIYOR', 'talepTarihi': '2026-12-14T08:00:00Z', 'belgeVar': true, 'aciklama': 'taşındık',
      },
      ('POST', '/kayitlarim/k1/iptal-talebi/geri-cek'): {'id': 'it1', 'durum': 'GERI_CEKILDI', 'talepTarihi': '2026-12-14T08:00:00Z'},
      ('GET', '/iade/taleplerim'): [
        {'id': 'i1', 'kayitId': 'k1', 'programAdi': 'Yüzme', 'durum': 'TALEP', 'tutarTalep': 300, 'talepTarihi': '2026-12-02T08:00:00Z'},
      ],
    }, uploader: up.bind);
    final r = (await s.requestCancel('k1', note: ' taşındık ', document: (path: '/tmp/rapor.jpg', name: 'rapor.jpg'), childId: 'c1')).dataOrNull!;
    expect(up.calls.single, ('/tmp/rapor.jpg', 'rapor.jpg', 'IPTAL_TALEBI', 'c1'));
    expect(calls.last.data, {'aciklama': 'taşındık', 'belgeId': 'b1'});
    expect((r.id, r.status, r.pending, r.hasDocument), ('it1', CancelRequestStatus.pending, true, true));

    expect((await s.withdrawCancelRequest('k1')).dataOrNull!.status, CancelRequestStatus.withdrawn);
    expect((await s.refundRequests()).dataOrNull!.single.open, isTrue);

    final busy = await service({('POST', '/kayitlarim/k1/iptal-talebi'): (409, 'kayit.iptal_talebi_mevcut')});
    final e = (await busy.requestCancel('k1') as Failure).error;
    expect(e.code, 'kayit.iptal_talebi_mevcut');
    expect(calls.last.data, isEmpty);
  });

  test('kayıt belgeleri eşlenir; yeniden yükleme KAYIT belgesiyle PUT', () async {
    final up = _FakeUploader();
    final s = await service({
      ('GET', '/kayitlarim/k1/belgeler'): [
        {'id': 'kb1', 'ad': 'Sağlık raporu', 'zorunlu': true, 'karar': 'UYGUN_DEGIL', 'not': 'Okunmuyor', 'dosyaAdi': 'r.jpg'},
        {'id': 'kb2', 'ad': 'Öğrenci belgesi', 'zorunlu': false, 'karar': 'UYGUN', 'oncekiKarardan': true},
      ],
      ('PUT', '/kayitlarim/k1/belgeler/kb1'): {'kayitDurumu': 'BELGE_INCELEMEDE', 'belgeDurumu': 'BEKLIYOR'},
    }, uploader: up.bind);
    final docs = (await s.documents('k1')).dataOrNull!;
    expect((docs[0].decision, docs[0].note, docs[0].fileName, docs[0].canReupload), (DocumentDecision.rejected, 'Okunmuyor', 'r.jpg', true));
    expect((docs[1].required, docs[1].fromEarlier, docs[1].canReupload), (false, true, false));

    expect(await s.reuploadDocument('k1', 'kb1', path: '/tmp/yeni.jpg', name: 'yeni.jpg', childId: 'c1'), isA<Success<void>>());
    expect(up.calls.single, ('/tmp/yeni.jpg', 'yeni.jpg', 'KAYIT', 'c1'));
    expect(calls.last.method, 'PUT');
    expect(calls.last.data, {'belgeId': 'b1'});
  });
}

/// Yüklemeyi ağa çıkmadan kaydeder; belge kimliği hep `b1`.
class _FakeUploader {
  final calls = <(String, String, String, String?)>[];

  LiveDocumentUploader bind(DioClient live) => _Uploader(live, this);
}

class _Uploader extends LiveDocumentUploader {
  _Uploader(super.live, this._fake);

  final _FakeUploader _fake;

  @override
  Future<ApiResult<String>> upload({
    required String path,
    required String fileName,
    required String entityType,
    String? entityId,
    String? childId,
    String? documentType,
    DateTime? validUntil,
  }) async {
    _fake.calls.add((path, fileName, entityType, childId));
    return const Success('b1');
  }
}
