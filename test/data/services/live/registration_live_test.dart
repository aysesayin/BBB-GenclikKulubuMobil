import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_application_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_cart_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_facility_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/registration_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ret: [code] kodlu ProblemDetails; [kod] null → gövdede `kod` yok (uç yayında değil).
class _Reject {
  const _Reject(this.code, [this.kod]);
  final int code;
  final String? kod;
}

class _Server {
  _Server(this.routes);
  final Map<String, Object? Function(RequestOptions o)> routes;
  final calls = <RequestOptions>[];

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final route = routes['${o.method} ${o.path}'];
          final body = route == null ? const _Reject(404) : route(o);
          if (body is _Reject) {
            final res = Response<Object?>(requestOptions: o, statusCode: body.code, data: {'title': 'x', 'status': body.code, 'kod': ?body.kod});
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, data: body), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: await CacheStore.create(), envelope: false);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 10, 16, 12);

  group('RegistrationMappers.status', () {
    test('kayitDurumu kodu, satış tarihleri (işaretsiz = UTC) ve açılış zamanı; doluluk', () {
      final s = RegistrationMappers.status({
        'kayitDurumu': {'kod': 'HENUZ_BASLAMADI', 'satisBaslangici': '2026-10-17T07:00:00', 'acilisaKalanSaniye': 90},
        'doluluk': 'BEKLEME_LISTESI',
      }, now: now);
      expect(s.code, RegistrationCode.notYetOpen);
      expect(s.salesStart, DateTime.utc(2026, 10, 17, 7).toLocal());
      expect(s.opensAt, now.add(const Duration(seconds: 90)));
      expect(s.occupancy, Occupancy.waitlist);
      expect(RegistrationMappers.status({'kayitDurumu': {'kod': 'ACIK', 'acilisaKalanSaniye': 90}}).opensAt, isNull);
    });

    test('kodlar ve eski yanıt geri dönüşleri', () {
      RegistrationCode code(Map<String, dynamic> j) => RegistrationMappers.status(j).code;
      expect(code({'kayitDurumu': {'kod': 'SATIS_BITTI'}}), RegistrationCode.salesEnded);
      expect(code({'kayitDurumu': {'kod': 'PROGRAM_BASLADI'}}), RegistrationCode.programStarted);
      expect(code({'kayitDurumu': {'kod': 'KAPALI'}}), RegistrationCode.closed);
      expect(code({'kayitDurumu': {'kod': 'DAVETLI'}}), RegistrationCode.invited);
      expect(code({'kayitDurumu': {'kod': 'YENI_KOD'}}), RegistrationCode.unknown);
      expect(code({'kayitModeli': 'DAVETLI', 'kayitAlinabilirMi': true}), RegistrationCode.invited);
      expect(code({'kayitAlinabilirMi': true}), RegistrationCode.open);
      expect(code({'kayitAlinabilirMi': false}), RegistrationCode.closed);
      expect(code(const {}), RegistrationCode.unknown);
      expect(RegistrationMappers.status({'doluluk': 'DOLU'}).occupancy, Occupancy.full);
    });
  });

  group('Program uçları', () {
    test('gruplar/uygunluk cocukId ile; seri programın kendisini atar; öneriler boşları atar', () async {
      final server = _Server({
        'GET /programlar/p1/gruplar/uygunluk': (_) => [
          {'grupId': 'g1', 'uygun': true},
          {'grupId': 'g2', 'uygun': false, 'nedenKodu': 'YAS', 'mesaj': 'Yaş uygun değil'},
        ],
        'GET /programlar/p1/seri': (_) => [
          {'id': 'p1', 'ad': 'Kendisi'},
          {'id': 'p2', 'ad': 'Yüzme', 'donemAdi': '2. dönem', 'kategoriTipi': 'ETKINLIK', 'kayitDurumu': {'kod': 'ACIK'}},
        ],
        'GET /rezervasyon/basvuru-onerileri': (_) => {
          'degerler': {'OKUL': ' Okul A ', 'VELI_ADI': '', 'VELI_TELEFONU': null},
        },
      });
      final s = LiveFacilityService(await server.client());

      final groups = (await s.groupAvailability('p1', childId: 'c1')).dataOrNull!;
      expect(groups.map((g) => (g.groupId, g.available)), [('g1', true), ('g2', false)]);
      expect(groups[1].message, 'Yaş uygun değil');
      expect(server.calls.last.queryParameters, {'cocukId': 'c1'});

      final periods = (await s.programSeries('p1')).dataOrNull!;
      expect(periods.single.id, 'p2');
      expect(periods.single.isEvent, isTrue);
      expect(periods.single.termLabel, '2. dönem');
      expect(periods.single.registration.code, RegistrationCode.open);

      expect((await s.applicationSuggestions()).dataOrNull, {'OKUL': 'Okul A'});
      expect(server.calls.last.queryParameters, isEmpty);
    });
  });

  group('Kayıtlarım uçları', () {
    test('iptal önizleme eşlenir; uç yoksa (kodsuz 404) null', () async {
      final server = _Server({
        'GET /kayitlarim/k1/iptal-onizleme': (_) => {
          'kayitId': 'k1',
          'programAdi': 'Yüzme',
          'iptalEdilebilir': true,
          'odenenTutar': 400,
          'kuponGeriYuklenecek': 50,
          'onayGerekir': true,
          'sureGecmis': true,
          'iptalTalebiGonderilebilir': false,
          'kurumIadeYontemi': 'KUPON',
          'bekleyenTalep': {'id': 'it1', 'durum': 'BEKLIYOR', 'talepTarihi': '2026-12-14T08:00:00Z'},
          'birlikteKapanacaklar': [{'kayitId': 'k2'}],
          'beklemeListesineTeklifGider': true,
          'iadeBakiyeKurumu': 'Gençlik Şb.',
        },
      });
      final s = LiveApplicationService(await server.client());
      final p = (await s.cancelPreview('k1')).dataOrNull!;
      expect((p.paid, p.couponRestored, p.closesTogether, p.offersToWaitlist), (400, 50, 1, true));
      expect((p.needsApproval, p.deadlinePassed, p.canRequest, p.refundMethod), (true, true, false, 'KUPON'));
      expect(p.pendingRequest?.pending, isTrue);
      expect(p.balanceInstitution, 'Gençlik Şb.');
      final missing = await s.cancelPreview('k9');
      expect(missing, isA<Success<Object?>>());
      expect(missing.dataOrNull, isNull);
    });

    test('başvuru yanıtları okunur; düzeltme PUT yanitlar ile gider; 422 hata döner', () async {
      final server = _Server({
        'GET /kayitlarim/k1/basvuru': (_) => {
          'yanitlar': [{'anahtar': 'OKUL', 'etiket': 'Okul', 'deger': 'Okul A'}],
          'saglikNotu': 'Astım',
        },
        'PUT /kayitlarim/k1/basvuru': (_) => '',
        'PUT /kayitlarim/k2/basvuru': (_) => const _Reject(422, 'kayit.basvuru_suresi_gecti'),
      });
      final s = LiveApplicationService(await server.client());
      final a = (await s.submittedApplication('k1')).dataOrNull!;
      expect(a.values, {'OKUL': 'Okul A'});
      expect(a.healthNote, 'Astım');

      expect(await s.updateApplication('k1', {'OKUL': 'Okul B', 'SAGLIK_NOTU': 'Yok'}), isA<Success<void>>());
      expect(server.calls.last.data, {'yanitlar': {'OKUL': 'Okul B', 'SAGLIK_NOTU': 'Yok'}});
      final r = await s.updateApplication('k2', const {});
      expect((r as Failure).error.code, 'kayit.basvuru_suresi_gecti');
    });
  });

  group('Sepet kalemi uçları', () {
    test('kalem başvurusu ve onaylanan metinler', () async {
      final server = _Server({
        'GET /rezervasyon/kalem/crt-1/basvuru': (_) => {
          'yanitlar': [{'anahtar': 'VELI_ADI', 'etiket': 'Veli adı', 'deger': 'Ayşe'}],
        },
        'GET /rezervasyon/kalem/crt-1/onaylar': (_) => [
          {'baslik': 'KVKK', 'icerik': 'metin', 'kabulAni': '2026-10-16T09:00:00Z'},
        ],
      });
      final s = LiveCartService(await server.client());
      expect((await s.itemApplication('crt-1')).dataOrNull?.values, {'VELI_ADI': 'Ayşe'});
      expect((await s.itemConsents('crt-1')).dataOrNull?.single.title, 'KVKK');
    });
  });
}
