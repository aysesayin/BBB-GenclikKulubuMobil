import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/app_login_reporter.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends Mock with ChangeNotifier implements SessionController {}

/// Canlı BU'AN adım ve uygulama girişi (docs/entegrasyon/mobil-buan.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<RequestOptions> calls;
  late CacheStore cache;

  Map<String, dynamic> adim(String kod, int esik, int tutar, String durum) =>
      {'kod': kod, 'tur': 'ADIM', 'ad': kod, 'grup': 'GUNLUK', 'tutar': tutar, 'otomatik': true, 'adimEsigi': esik, 'kisiDurumu': durum};

  Future<LiveBuanTasksService> service(Map<String, Object Function(RequestOptions)> routes) async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    calls = [];
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final route = routes['${o.method} ${o.path}'];
          final body = route?.call(o) ?? {'status': 404, 'kod': 'yok'};
          final status = body is Map && body['status'] is int ? body['status'] as int : 200;
          final r = Response<Object?>(requestOptions: o, statusCode: status, data: body);
          if (status >= 400) {
            h.reject(DioException(requestOptions: o, response: r, type: DioExceptionType.badResponse), true);
          } else {
            h.resolve(r, true);
          }
        },
      ),
    );
    return LiveBuanTasksService(
      DioClient(dio: dio, cache: cache, envelope: false),
      deviceId: () => 'kurulum-1',
      stepSource: () => 'HEALTHKIT',
    );
  }

  test('mobil BU\'AN kapalıysa adım ekranı yok (UnavailableException), görev listesi istenmez', () async {
    final s = await service({'GET /buan/mobil-durumu': (_) => {'etkin': false}});
    expect((await s.steps()).errorOrNull, isA<UnavailableException>());
    expect(calls.map((c) => c.path), ['/buan/mobil-durumu']);
  });

  test('hedef: tamamlanmamış en düşük ADIM eşiği; bildirim gövdesi ve kazanılan puan', () async {
    final s = await service({
      'GET /buan/mobil-durumu': (_) => {'etkin': true},
      'GET /buan/gorevler': (_) => [
        adim('ADIM_12K', 12000, 100, 'YAPILABILIR'),
        adim('ADIM_5K', 5000, 20, 'TAMAMLANDI'),
        adim('ADIM_8K', 8000, 50, 'YAPILABILIR'),
      ],
      'POST /buan/adim': (_) => {'tarih': '2026-12-06', 'adimSayisi': 8421, 'guncellendi': true, 'kazanilanPuan': 50},
    });
    final summary = (await s.steps()).dataOrNull!;
    expect((summary.goal, summary.reward, summary.claimed), (8000, 50, false));

    final r = (await s.reportSteps(date: '2026-12-06', steps: 8421)).dataOrNull!;
    final post = calls.firstWhere((c) => c.path == '/buan/adim');
    expect(post.data, {'tarih': '2026-12-06', 'adimSayisi': 8421, 'cihazKimligi': 'kurulum-1', 'kaynak': 'HEALTHKIT'});
    expect(r.steps, 8421);
    expect(r.awarded, 50);
  });

  test('web kanallı oturum → 403 buan.mobil_kanal_gerekli', () async {
    final s = await service({
      'POST /buan/adim': (_) => {'status': 403, 'kod': 'buan.mobil_kanal_gerekli', 'title': 'Mobil giriş gerekli'},
    });
    final e = (await s.reportSteps(date: '2026-12-06', steps: 10)).errorOrNull;
    expect(e, isA<ForbiddenException>());
    expect(e?.code, 'buan.mobil_kanal_gerekli');
  });

  test('uygulama girişi: oturum açıkken günde bir; ağ hatasında ertesi açılışta yeniden denenir', () async {
    var fail = true;
    final s = await service({
      'POST /buan/uygulama-girisi': (_) => fail ? {'status': 500, 'kod': 'x'} : {'kazanilanPuan': 10},
    });
    final session = _Session();
    when(() => session.isGuest).thenReturn(false);
    var day = DateTime(2026, 12, 6, 9);
    final reporter = BuanAppLoginReporter(session: session, cache: cache, send: s.appLogin, clock: () => day);

    await reporter.report();
    fail = false;
    await reporter.report();
    await reporter.report();
    final sent = calls.where((c) => c.path == '/buan/uygulama-girisi').toList();
    expect(sent, hasLength(2), reason: 'hata sonrası bir kez daha, başarıdan sonra o gün yok');
    expect(sent.last.data, {'cihazKimligi': 'kurulum-1'});

    day = day.add(const Duration(days: 1));
    await reporter.report();
    expect(calls.where((c) => c.path == '/buan/uygulama-girisi'), hasLength(3));

    when(() => session.isGuest).thenReturn(true);
    day = day.add(const Duration(days: 1));
    await reporter.report();
    expect(calls.where((c) => c.path == '/buan/uygulama-girisi'), hasLength(3), reason: 'misafirde gönderilmez');
  });
}
