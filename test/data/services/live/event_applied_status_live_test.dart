import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_event_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// MOBIL_EKSIKLER D6: `ProgramDetayDto`'da `basvuruDurumu` yok; etkinlik detayındaki "başvurdun" durumu oturum açıkken
/// `kayitlarim`'daki etkin kayıttan çıkarılır.
const _id = '0193a000-0000-7000-8000-000000000001';

Map<String, dynamic> _detail([Map<String, dynamic> extra = const {}]) => {
  ...(jsonDecode(File('assets/live_fixtures/content/program_detay.json').readAsStringSync()) as Map).cast<String, dynamic>(),
  ...extra,
};

Map<String, dynamic> _reg(String programId, String durum, {String odeme = 'ODENDI'}) => {
  'id': 'k-$programId-$durum',
  'programId': programId,
  'programAdi': 'Program',
  'durum': durum,
  'odemeDurumu': odeme,
};

Future<(LiveEventService, List<String>)> _service({
  required Map<String, dynamic> detail,
  List<Map<String, dynamic>>? registrations,
  bool signedIn = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final cache = await CacheStore.create();
  final calls = <String>[];
  final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (o, h) {
        calls.add(o.path);
        final data = switch (o.path) {
          '/programlar/$_id' => detail,
          '/kayitlarim' when registrations != null => {'kayitlar': registrations},
          _ => null,
        };
        if (data == null) {
          return h.reject(
            DioException(
              requestOptions: o,
              response: Response(requestOptions: o, statusCode: 500, data: {'title': 'hata', 'status': 500}),
            ),
          );
        }
        h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: data), true);
      },
    ),
  );
  final client = DioClient(dio: dio, cache: cache, envelope: false);
  return (LiveEventService(client, isAuthenticated: () => signedIn), calls);
}

void main() {
  group('LiveEventService.detail · kayitlarim ile başvuru durumu', () {
    test('etkin kaydı olan programda applied', () async {
      final (svc, _) = await _service(
        detail: _detail(),
        registrations: [_reg('baska', 'ONAYLANDI'), _reg(_id, 'ONAYLANDI')],
      );
      final d = (await svc.detail(_id) as Success).data;
      expect(d.applicationStatus, 'applied');
    });

    test('ödeme bekleyen ve belge incelemedeki kayıt da applied; kayıt kapalı programda closed yerine applied', () async {
      for (final reg in [_reg(_id, 'BEKLEMEDE', odeme: 'BEKLEMEDE'), _reg(_id, 'BELGE_INCELEMEDE')]) {
        final (svc, _) = await _service(detail: _detail({'kayitAlinabilirMi': false}), registrations: [reg]);
        expect((await svc.detail(_id) as Success).data.applicationStatus, 'applied', reason: reg['durum'] as String);
      }
    });

    test('bekleme listesindeyse waitlisted; iptal ve tamamlanan kayıt sayılmaz', () async {
      final (waiting, _) = await _service(detail: _detail(), registrations: [_reg(_id, 'BEKLEME_LISTESI')]);
      expect((await waiting.detail(_id) as Success).data.applicationStatus, 'waitlisted');

      final (past, _) = await _service(
        detail: _detail(),
        registrations: [_reg(_id, 'VATANDAS_IPTAL'), _reg(_id, 'TAMAMLANDI')],
      );
      expect((await past.detail(_id) as Success).data.applicationStatus, 'none');
    });

    test('misafirde kayitlarim istenmez', () async {
      final (svc, calls) = await _service(detail: _detail(), registrations: [_reg(_id, 'ONAYLANDI')], signedIn: false);
      expect((await svc.detail(_id) as Success).data.applicationStatus, 'none');
      expect(calls, isNot(contains('/kayitlarim')));
    });

    test('sunucu durumu verdiyse o kalır; kayitlarim detayla aynı anda istenir; liste alınamazsa sunucunun durumu kalır', () async {
      final (given, calls) = await _service(detail: _detail({'basvuruDurumu': 'ONAYLANDI'}), registrations: []);
      expect((await given.detail(_id) as Success).data.applicationStatus, 'applied');
      // Kayıt listesi detay yanıtını beklemez (tek tur): ikisi de detay gelmeden gönderilir.
      expect(calls.take(2), containsAll(['/programlar/$_id', '/kayitlarim']));

      final (failing, _) = await _service(detail: _detail());
      final r = await failing.detail(_id);
      expect(r, isA<Success<dynamic>>());
      expect((r as Success).data.applicationStatus, 'none');
    });
  });
}
