import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/point_movement.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/firm_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_firm_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/firm_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı firma paneli (`firma/*`), veli çocuk ligi (`buan/lig/cocuklar`) ve Bursa Hesabı puan hareketleri
/// (`puan-hareketlerim`): yollar, gövdeler ve alan eşlemesi (FirmaController / BuanIlerlemeController / HediyelerController).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<RequestOptions> calls;

  Future<DioClient> client(Map<String, Object Function(RequestOptions)> routes) async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    calls = [];
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final body = routes['${o.method} ${o.path}']?.call(o) ?? {'status': 404, 'kod': 'yok'};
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
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  const f = '11111111-1111-1111-1111-111111111111';
  const o = '22222222-2222-2222-2222-222222222222';

  group('firma', () {
    test('yetkililik, panel, QR ve kullanımlar', () async {
      final live = LiveFirmService(
        await client({
          'GET /firma/yetkililigim': (_) => [
            {'isOrtagiId': f, 'ad': 'Kahve Durağı', 'logoMetni': 'KD', 'logoUrl': null},
          ],
          'GET /firma/$f': (_) => {
            'isOrtagiId': f,
            'ad': 'Kahve Durağı',
            'logoMetni': 'KD',
            'logoUrl': 'https://depo/logo.png',
            'firsatlar': [
              {'id': o, 'baslik': 'Filtre kahve', 'indirimEtiketi': '%20', 'buanKazanim': 25, 'kalanStok': null, 'bitisAni': '2026-12-31T20:59:00Z'},
            ],
            'eskiKodAlani': true,
          },
          'GET /firma/$f/firsatlar/$o/qr': (_) => {
            'icerik': 'https://site/firsat-okut#f=$o&y=x&k=abc',
            'kisaKod': '482913',
            'sonAn': '2026-12-11T09:00:30Z',
            'yenilemeSaniye': 30,
            'sunucuAni': '2026-12-11T09:00:04Z',
          },
          'GET /firma/$f/kullanimlar': (_) => [
            {'talepId': 'r1', 'firsatId': o, 'firsatBasligi': 'Filtre kahve', 'kullanimAni': '2026-12-11T08:00:00Z', 'kisiAdi': 'Ay*** Y.', 'buanKazanim': 25, 'eskiKod': true},
          ],
        }),
      );
      final firms = (await live.memberships()).dataOrNull!;
      expect((firms.single.id, firms.single.name, firms.single.logoText, firms.single.logoUrl), (f, 'Kahve Durağı', 'KD', null));

      final panel = (await live.panel(f)).dataOrNull!;
      expect(panel.legacyCodes, isTrue);
      expect(panel.firm.logoUrl, 'https://depo/logo.png');
      final offer = panel.offers.single;
      expect((offer.id, offer.title, offer.discountLabel, offer.buanReward, offer.stockLeft), (o, 'Filtre kahve', '%20', 25, null));
      expect(offer.endsAt?.isUtc, isFalse);

      final qr = (await live.qr(f, o)).dataOrNull!;
      expect((qr.shortCode, qr.refreshSeconds), ('482913', 30));
      expect(qr.expiresAt.difference(qr.serverNow), const Duration(seconds: 26));

      final u = (await live.usages(f)).dataOrNull!.single;
      expect((u.requestId, u.personName, u.buanReward, u.legacyCode), ('r1', 'Ay*** Y.', 25, true));
    });

    test('logoUrl: göreli medya yolu API köküne tamamlanır; yalnız https ve site içi yol', () {
      String? logo(Object? v) => FirmMappers.summary({'isOrtagiId': 'f', 'ad': 'A', 'logoUrl': v}).logoUrl;
      expect(logo('/api/v1/medya/m1/icerik?boy=800'), Uri.parse(ApiConfig.liveBaseUrl).resolve('/api/v1/medya/m1/icerik?boy=800').toString());
      expect(logo('https://depo/logo.png'), 'https://depo/logo.png');
      expect(logo('http://depo/logo.png'), isNull);
      expect(logo('//baska.site/logo.png'), isNull);
      expect(logo('javascript:alert(1)'), isNull);
      expect(logo(null), isNull);
      expect(logo(''), isNull);
    });

    test('eski kod gövdesi ve sonucu; davet bilgi/kabul ve hata kodları', () async {
      final live = LiveFirmService(
        await client({
          'POST /firma/$f/eski-kod/dogrula': (_) => {
            'gecerliMi': true,
            'durum': 'AKTIF',
            'mesaj': 'Kod geçerli',
            'talepId': 'r9',
            'firsatId': o,
            'firsatBasligi': 'Filtre kahve',
            'isOrtagiAdi': 'Kahve Durağı',
            'indirimEtiketi': '%20',
            'talepAni': '2026-12-10T10:00:00Z',
            'kisiAdi': 'Ay*** Y.',
          },
          'POST /firma/$f/eski-kod/kullan': (_) => {'status': 422, 'kod': 'firsat.kod_kullanilamaz'},
          'POST /firma/davet/bilgi': (_) => {'firmaAdi': 'Kahve Durağı', 'yetkiliAdi': 'Ayşe', 'sonAn': '2026-12-14T09:00:00Z'},
          'POST /firma/davet/kabul': (_) => {'status': 409, 'kod': 'firma.zaten_yetkili'},
        }),
      );
      final check = (await live.verifyLegacyCode(f, code: 'GKF-1', offerId: o)).dataOrNull!;
      expect(calls.last.data, {'kod': 'GKF-1', 'firsatId': o});
      expect((check.usable, check.personName, check.offerTitle), (true, 'Ay*** Y.', 'Filtre kahve'));

      await live.verifyLegacyCode(f, code: '123456');
      expect(calls.last.data, {'kod': '123456'}, reason: 'fırsat seçilmediyse alan gönderilmez');

      final used = await live.useLegacyCode(f, code: 'GKF-1');
      expect((used as Failure).error, isA<ValidationException>().having((e) => e.code, 'code', 'firsat.kod_kullanilamaz'));

      final invite = (await live.inviteInfo('K' * 43)).dataOrNull!;
      expect(calls.last.data, {'kod': 'K' * 43});
      expect((invite.firmName, invite.personName), ('Kahve Durağı', 'Ayşe'));

      final accepted = await live.acceptInvite('K' * 43);
      expect((accepted as Failure).error, isA<ConflictException>());
    });

    test('davet kabulü yetkililik listesini yeniler', () async {
      final live = LiveFirmService(
        await client({
          'POST /firma/davet/kabul': (_) => {'isOrtagiId': f, 'firmaAdi': 'Kahve Durağı'},
          'GET /firma/yetkililigim': (_) => [
            {'isOrtagiId': f, 'ad': 'Kahve Durağı', 'logoMetni': 'KD'},
          ],
        }),
      );
      final repo = FirmRepositoryImpl(live);
      expect(repo.memberships.value, isEmpty);
      final r = await repo.acceptInvite('K' * 43);
      expect(r.dataOrNull?.id, f);
      expect(repo.memberships.value.single.id, f);
    });
  });

  group('BU\'AN veli ve puan hareketleri', () {
    test('çocuk ligi: liste, lige alma gövdesi ve ligden çıkarma', () async {
      final live = LiveBuanService(
        await client({
          'GET /buan/lig/cocuklar': (_) => [
            {'cocukId': 'c1', 'ad': 'Deniz', 'hesapVar': true, 'yetiskin': false, 'katiliyor': false, 'ilceKodu': null},
            {'cocukId': 'c2', 'ad': 'Ece', 'hesapVar': false, 'yetiskin': false, 'katiliyor': false},
          ],
          'POST /buan/lig/cocuklar/c1/katilim': (_) =>
              {'cocukId': 'c1', 'ad': 'Deniz', 'hesapVar': true, 'yetiskin': false, 'katiliyor': true, 'ilceKodu': 'NILUFER'},
          'DELETE /buan/lig/cocuklar/c1/katilim': (_) =>
              {'cocukId': 'c1', 'ad': 'Deniz', 'hesapVar': true, 'yetiskin': false, 'katiliyor': false, 'ilceKodu': 'NILUFER'},
        }),
      );
      final kids = (await live.childLeagues()).dataOrNull!;
      expect(kids.map((c) => (c.childId, c.hasAccount, c.joined)), [('c1', true, false), ('c2', false, false)]);

      final joined = (await live.joinChildLeague('c1', districtId: 'NILUFER')).dataOrNull!;
      expect(calls.last.data, {'onay': true, 'ilceKodu': 'NILUFER'});
      expect((joined.joined, joined.districtId), (true, 'NILUFER'));

      final left = (await live.leaveChildLeague('c1')).dataOrNull!;
      expect(left.joined, isFalse);
    });

    test('çocuk ligi ucu yoksa (404) "yakında"', () async {
      final live = LiveBuanService(await client({}));
      expect((await live.childLeagues() as Failure).error, isA<UnavailableException>());
    });

    test('puan hareketleri: sayfa, tür eşlemesi, işaretli tutar; 503 hediye.kapali pazarı kapatır', () async {
      final live = LiveBuanService(
        await client({
          'GET /puan-hareketlerim': (r) => r.queryParameters['sayfa'] == 1
              ? {
                  'kayitlar': [
                    {'id': 'a', 'tip': 'Kazanim', 'tutar': 50, 'baslik': 'Kitap oku', 'zaman': '2026-12-11T08:00:00Z'},
                    {'id': 'b', 'tip': 'Harcama', 'tutar': -300, 'baslik': 'Teleferik', 'hediyeTalebiId': 'h1', 'zaman': '2026-12-10T08:00:00Z'},
                    {'id': 'c', 'tip': 'Ters', 'tutar': 300, 'zaman': '2026-12-10T09:00:00Z'},
                    {'id': 'd', 'tip': 'Expiry', 'tutar': -20, 'zaman': '2026-12-01T00:00:00Z'},
                    {'id': 'e', 'tip': 'HesapBirlestirme', 'tutar': 10, 'zaman': '2026-11-30T00:00:00Z'},
                  ],
                  'sayfa': 1,
                  'boyut': 20,
                  'toplamKayit': 25,
                }
              : {'status': 503, 'kod': 'hediye.kapali'},
        }),
      );
      final page = (await live.pointMovements()).dataOrNull!;
      expect(calls.last.queryParameters, {'sayfa': 1, 'boyut': LiveBuanService.historyPageSize});
      expect(page.nextPage, 2);
      expect(page.items.map((m) => m.type), [
        PointMovementType.earn,
        PointMovementType.spend,
        PointMovementType.refund,
        PointMovementType.expiry,
        PointMovementType.other,
      ]);
      expect(page.items[1].amount, -300);
      expect(page.items[2].title, isNull);

      final BuanRepository repo = BuanRepositoryImpl(live);
      final closed = await repo.pointMovements(page: 2);
      expect((closed as Failure).error, isA<MaintenanceException>());
    });
  });
}
