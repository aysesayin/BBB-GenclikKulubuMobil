import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_application_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<RequestOptions> calls;

  Future<LiveApplicationService> service(Map<(String, String), Object?> routes, {int status = 200}) async {
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    calls = [];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final body = routes[(o.method, o.path)];
          if (body is int) {
            final res = Response<Object?>(
              requestOptions: o,
              statusCode: body,
              data: {'title': 'Açık iade talebi var.', 'status': body, 'kod': 'iade.acik_talep_var'},
            );
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : status, data: body), true);
        },
      ),
    );
    return LiveApplicationService(DioClient(dio: dio, cache: await CacheStore.create(), envelope: false));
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

  test('iade: hesap, talep (kupon kodu), açık talep 422', () async {
    final s = await service({
      ('GET', '/iade/hesapla/k1'): {
        'basarili': true, 'iadeTutari': 300, 'odenenTutar': 400, 'kullanilanTutar': 100, 'yontem': 'KUPON',
        'katilinanDers': 2, 'toplamDers': 8, 'kesintiTutari': 0, 'kesintiYuzde': 0,
      },
      ('POST', '/iade/talep'): {'basarili': true, 'iadeId': 'i1', 'tutar': 300, 'paraIadeEdildi': false, 'kuponKodu': 'IADE-1'},
      ('GET', '/iade/taleplerim'): [
        {'id': 'i1', 'kayitId': 'k1', 'programAdi': 'Yüzme', 'durum': 'TALEP', 'tutarTalep': 300, 'katilinanDers': 2, 'toplamDers': 8, 'talepTarihi': '2026-12-02T08:00:00Z'},
      ],
    });
    final q = (await s.refundQuote('k1')).dataOrNull!;
    expect((q.amount, q.paid, q.coupon, q.attended, q.total), (300, 400, true, 2, 8));
    final res = (await s.requestRefund('k1')).dataOrNull!;
    expect(calls.last.data, {'kayitId': 'k1'});
    expect((res.amount, res.couponCode), (300, 'IADE-1'));
    expect((await s.refundRequests()).dataOrNull!.single.open, isTrue);

    final busy = await service({('POST', '/iade/talep'): 422});
    final e = (await busy.requestRefund('k1') as Failure).error;
    expect(e, isA<ValidationException>());
    expect(e.code, 'iade.acik_talep_var');
  });
}
