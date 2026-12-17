import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_celebration.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/counter_use.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_buan_tasks_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_coupon_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_opportunity_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/application_detail_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/cart_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/opportunity_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Web'in Aralık 2026 paketleri: Paket F (kasada QR, `buanKazanim`), BU'AN kutlamaları, Paket D (kurum bazlı bakiye,
/// kalan değerli kupon, bakiyeye iade) ve bildirim alanı `hedefBaglanti`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calls = <RequestOptions>[];
  late Map<String, Object? Function(RequestOptions o)> routes;

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final route = routes['${o.method} ${o.path}'];
          if (route == null) {
            final res = Response<Object?>(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404});
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          final body = route(o);
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, data: body), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  setUp(() {
    calls.clear();
    routes = {};
  });

  group('Kasada okutma (KASADA_QR)', () {
    const site = 'https://genclik.bursa.bel.tr';

    test('yalnız sitenin kökeni ve /firsat-okut yolu; f, y, k fragment\'tan', () {
      final c = CounterCode.tryParse('$site/firsat-okut#f=F1&y=Y1&k=abcDEF_-12345678', siteUrl: site)!;
      expect((c.f, c.y, c.k, c.isShort), ('F1', 'Y1', 'abcDEF_-12345678', false));
      expect(c.toJson(), {'f': 'F1', 'y': 'Y1', 'k': 'abcDEF_-12345678'});
      expect(CounterCode.tryParse('https://kotu.example/firsat-okut#f=F&y=Y&k=K', siteUrl: site), isNull);
      expect(CounterCode.tryParse('$site/baska#f=F&y=Y&k=K', siteUrl: site), isNull);
      expect(CounterCode.tryParse('$site/firsat-okut#f=F&k=K', siteUrl: site), isNull, reason: 'y eksik');
      expect(CounterCode.tryParse('GKQR.plc-asik-veysel-gm.demo', siteUrl: site), isNull, reason: 'tesis QR\'ı');
    });

    test('kısa kod: 6 rakam, boşluklar atılır; gövde yalnız {k}', () {
      expect(CounterCode.tryShort('482 913')!.toJson(), {'k': '482913'});
      expect(CounterCode.tryShort('48291'), isNull);
      expect(CounterCode.tryShort('48291a'), isNull);
    });

    test('POST firsatlar/okut → CounterUse; buanKazanim liste ve detayda', () async {
      routes['POST /firsatlar/okut'] = (_) => {
        'talepId': 't1',
        'firsatId': 'f1',
        'firsatBasligi': 'Kahve %20',
        'isOrtagiAdi': 'Kafe',
        'indirimEtiketi': '%20',
        'kullanimAni': '2026-12-10T12:00:10Z',
        'buanKazanim': 40,
        'tekrarMi': false,
      };
      final s = LiveOpportunityService(await client(), cache: await CacheStore.create());
      final r = await s.redeemAtCounter(const CounterCode(f: 'f1', y: 'y1', k: 'k1'));
      expect(calls.single.data, {'f': 'f1', 'y': 'y1', 'k': 'k1'});
      final u = r.dataOrNull!;
      expect((u.title, u.partnerName, u.discountLabel, u.buanReward, u.repeat), ('Kahve %20', 'Kafe', '%20', 40, false));

      final summary = OpportunityMappers.summary({'id': 'f1', 'kullanimModeli': 'KASADA_QR', 'buanKazanim': 25});
      expect(summary.buanReward, 25);
      expect(OpportunityMappers.summary({'id': 'f2'}).buanReward, 0, reason: 'boş = ödülsüz');
      expect(OpportunityMappers.detail({'id': 'f1', 'buanKazanim': 25}).buanReward, 25);
      expect(OpportunityMappers.counterUse({'buanKazanim': null, 'tekrarMi': true}).buanReward, isNull);
    });
  });

  group('BU\'AN kutlamaları', () {
    test('GET kutlamalar → öğeler, toplam, seri; goruldu sonAn ile', () async {
      routes['GET /buan/kutlamalar'] = (_) => {
        'ogeler': [
          {'tur': 'PUAN', 'an': '2026-12-10T10:00:00Z', 'baslik': 'Uygulamaya giriş', 'tutar': 10, 'gorevTuru': 'UYGULAMA_GIRIS'},
          {'tur': 'SERI', 'tutar': 50, 'seriGun': 7},
          {'tur': 'ROZET', 'baslik': 'İlk adım', 'ikon': 'steps', 'tutar': 0},
          {'tur': 'YENI_TUR'},
        ],
        'toplamPuan': 60,
        'sonAn': '2026-12-10T10:00:05.123Z',
        'seri': {'gun': 7, 'hedef': 7},
      };
      routes['POST /buan/kutlamalar/goruldu'] = (_) => '';
      final s = LiveBuanTasksService(await client());
      final c = (await s.celebrations()).dataOrNull!;
      expect(c.items.map((i) => i.type), [
        BuanCelebrationType.points,
        BuanCelebrationType.streak,
        BuanCelebrationType.badge,
        BuanCelebrationType.unknown,
      ]);
      expect((c.total, c.lastAt, c.streak?.days, c.streak?.target), (60, '2026-12-10T10:00:05.123Z', 7, 7));
      expect(c.items[1].streakDays, 7);
      expect(await s.markCelebrationsSeen(c.lastAt!), isA<Success<void>>());
      expect(calls.last.data, {'an': '2026-12-10T10:00:05.123Z'});
    });
  });

  group('Kurum bazlı bakiye (karar 0007)', () {
    test('Kuponlarım: hesaplar kurum başına; kalanTutar kuponun değeri; hareket kurum adıyla', () async {
      routes['GET /bakiyem'] = (_) => {
        'bakiye': 150,
        'hesaplar': [
          {'kurumId': 'k1', 'kurumAdi': 'Gençlik Merkezi', 'bakiye': 100},
          {'kurumId': null, 'kurumAdi': null, 'bakiye': 50},
        ],
      };
      routes['GET /kuponlarim'] = (_) => [
        {'id': 'c1', 'kod': 'IADE1', 'tip': 'TUTAR', 'deger': 200, 'kalanTutar': 80, 'kullanilabilirMi': true},
        {'id': 'c2', 'kod': 'Y10', 'tip': 'YUZDE', 'deger': 10, 'kullanilabilirMi': true},
      ];
      routes['GET /bakiye/hareketler'] = (_) => {
        'kayitlar': [
          {'id': 'h1', 'tip': 'IADE', 'tutar': 100, 'oncekiBakiye': 0, 'sonrakiBakiye': 100, 'aciklama': 'İade', 'kurumAdi': 'Gençlik Merkezi'},
        ],
      };
      final s = LiveCouponService(await client());
      final w = (await s.wallet()).dataOrNull!;
      expect(w.balance, 150);
      expect(w.accounts.map((a) => (a.institutionName, a.balance)), [('Gençlik Merkezi', 100), (null, 50)]);
      expect(w.items.map((c) => c.value), [80, 10]);
      expect((await s.movements()).dataOrNull!.single.title, 'İade · Gençlik Merkezi');
    });

    test('sepet: kullanilabilir varsa "Bakiyemi kullan" tutarı o; kupon kalanTutar', () {
      expect(CartMappers.wallet(bakiye: {'bakiye': 150, 'kullanilabilir': 60}).balance, 60);
      expect(CartMappers.wallet(bakiye: {'bakiye': 150}).balance, 150);
      expect(CartMappers.coupon({'id': 'c', 'tip': 'TUTAR', 'deger': 200, 'kalanTutar': 80}).value, 80);
    });

    test('iade talebi: bakiyeye tamamlanan iadede kurum adı', () {
      expect(ApplicationDetailMappers.refund({'id': 'i', 'kayitId': 'k', 'bakiyeKurumAdi': 'Gençlik Merkezi'}).balanceInstitution, 'Gençlik Merkezi');
      expect(ApplicationDetailMappers.refund({'id': 'i', 'kayitId': 'k'}).balanceInstitution, isNull);
    });
  });

  group('Bildirim alanı', () {
    test('hedefBaglanti → ekran; bilinmeyen yol eski hedefTipi\'ne düşer', () {
      expect(NotificationMappers.link({'hedefBaglanti': '/hesabim/bakiye'})!.type, 'coupons');
      expect(NotificationMappers.link({'hedefBaglanti': '/hesabim/basvurular/'}), const AppLink(type: 'applications'));
      // İptal / iade ve ders iptali bildirimleri Başvurularım'ın sekmesini taşır (web 862bb9b1).
      expect(
        NotificationMappers.link({'olayKodu': 'GEC_ODEME_GERI_ODENDI', 'hedefBaglanti': '/hesabim/basvurular?durum=iptal-iade'}),
        const AppLink(type: 'applications', id: 'iptal-iade'),
      );
      expect(routeForLink(const AppLink(type: 'applications', id: 'iptal-iade')), '${Routes.applications}?durum=iptal-iade');
      // Başka kimlik (ör. bekleme teklifi) sekme sayılmaz.
      expect(routeForLink(const AppLink(type: 'applications', id: 'teklif-1')), Routes.applications);
      expect(NotificationMappers.link({'hedefBaglanti': '/hesabim/hediyelerim'})!.type, 'myGifts');
      expect(NotificationMappers.link({'hedefBaglanti': '/bilinmiyor', 'hedefTipi': 'TICKET'})!.type, 'support');
      expect(NotificationMappers.link({'hedefBaglanti': null}), isNull);
    });
  });
}
