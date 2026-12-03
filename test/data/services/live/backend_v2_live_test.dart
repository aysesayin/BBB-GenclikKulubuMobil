import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_result.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_cart_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_device_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_event_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_notification_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_place_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_search_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/cart_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/content_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/place_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Backend sözleşmesi v2 (okundu ucu, sepet bitişi / DELETE, kategoriId/kategoriTipi, basvuruDurumu,
/// tesisler/yakinimda, cihaz token): yeni davranışlar + uç yayında değilken (404/405) geri dönüşler.

Object? fixture(String dir, String name) => jsonDecode(File('assets/live_fixtures/$dir/$name.json').readAsStringSync());
Map<String, dynamic> fixtureMap(String dir, String name) => (fixture(dir, name) as Map).cast<String, dynamic>();
List<Map<String, dynamic>> rows(Object? v) => [for (final e in v as List) (e as Map).cast<String, dynamic>()];

/// Rota yanıtı: `''` → 204; [Status] → o kodla ProblemDetails reddi; diğer → 200 gövde.
class Status {
  const Status(this.code);
  final int code;
}

class _FakeServer {
  _FakeServer(this.routes);
  final Map<String, Object? Function(RequestOptions o)> routes;
  final calls = <RequestOptions>[];

  Future<DioClient> client() async {
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final route = routes['${o.method} ${o.path}'];
          final body = route == null ? const Status(404) : route(o);
          if (body is Status) {
            final res = Response<Object?>(requestOptions: o, statusCode: body.code, data: {'title': 'yok', 'status': body.code, 'kod': 'yok'});
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, data: body), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<RequestOptions> of(String method, String path) => calls.where((c) => c.method == method && c.path == path).toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bildirimler', () {
    test('hedefTipi/hedefId → AppLink (PROGRAM id taşır, KAYIT/ODEME → applications, TICKET → support, ANKET → surveys, yok → null)', () {
      expect(NotificationMappers.link({'hedefTipi': 'PROGRAM', 'hedefId': 'p-1'}), isNotNull);
      expect(NotificationMappers.link({'hedefTipi': 'PROGRAM', 'hedefId': 'p-1'})!.type, 'event');
      expect(NotificationMappers.link({'hedefTipi': 'PROGRAM', 'hedefId': 'p-1'})!.id, 'p-1');
      expect(NotificationMappers.link({'hedefTipi': 'KAYIT', 'hedefId': 'k-1'})!.type, 'applications');
      expect(NotificationMappers.link({'hedefTipi': 'KAYIT', 'hedefId': 'k-1'})!.id, isNull);
      expect(NotificationMappers.link({'hedefTipi': 'ODEME', 'hedefId': 'o-1'})!.type, 'applications');
      expect(NotificationMappers.link({'hedefTipi': 'TICKET', 'hedefId': 't-1'})!.type, 'support');
      expect(NotificationMappers.link({'hedefTipi': 'ANKET', 'hedefId': 'a-1'})!.type, 'surveys');
      expect(NotificationMappers.link({'hedefTipi': 'ANKET', 'hedefId': 'a-1'})!.id, isNull, reason: 'hedefId gönderim kimliği değil → listeye');
      expect(NotificationMappers.link({'hedefTipi': 'BILINMEYEN'}), isNull);
      expect(NotificationMappers.link(const {}), isNull);

      final n = rows(fixture('profile', 'bildirimlerim')).map(NotificationMappers.notification).toList();
      expect(n.first.link?.type, 'applications');
      expect(n.last.link, isNull);
    });

    test('readAll → POST bildirimlerim/okundu {bildirimIdler: []} (204); yerel işaretleme yapılmaz', () async {
      final server = _FakeServer({'GET /bildirimlerim': (_) => fixture('profile', 'bildirimlerim'), 'POST /bildirimlerim/okundu': (_) => ''});
      final client = await server.client(); // SharedPreferences sahtesini kurar; önbellek ondan sonra açılır.
      final cache = await CacheStore.create();
      final svc = LiveNotificationService(client, cache: cache);
      expect(await svc.readAll(), isA<Success<void>>());
      expect(server.of('POST', '/bildirimlerim/okundu').single.data, {'bildirimIdler': <String>[]});
      expect(cache.readList(LiveNotificationService.readIdsKey), isEmpty);
    });

    test('readAll: uç 404 → yerel işaretleme (liste okundu sayılır); read(id) 404 → yerel', () async {
      final server = _FakeServer({'GET /bildirimlerim': (_) => fixture('profile', 'bildirimlerim')});
      final client = await server.client(); // SharedPreferences sahtesini kurar; önbellek ondan sonra açılır.
      final cache = await CacheStore.create();
      final svc = LiveNotificationService(client, cache: cache);
      expect((await svc.list()).dataOrNull!.where((n) => n.unread), hasLength(1));
      expect(await svc.readAll(), isA<Success<void>>());
      expect(server.of('POST', '/bildirimlerim/okundu'), hasLength(1));
      expect(cache.readList(LiveNotificationService.readIdsKey), contains('0193a0b1-8888-7000-8000-000000000013'));
      expect((await svc.list()).dataOrNull!.where((n) => n.unread), isEmpty);

      expect(await svc.read('x-1'), isA<Success<void>>());
      expect(server.of('POST', '/bildirimlerim/x-1/okundu'), hasLength(1));
      expect(cache.readList(LiveNotificationService.readIdsKey), contains('x-1'));
    });
  });

  group('Sepet', () {
    test('SepetDto.rezervasyonBitis / sunucuZamani → Cart; yoksa kalem bitişi, o da yoksa hatırlanan değer', () {
      final c = CartMappers.cart(fixtureMap('services', 'rezervasyon'), expiresAt: DateTime.utc(2030));
      expect(c.expiresAt, DateTime.utc(2026, 10, 16, 15, 5));
      expect(c.serverTime, DateTime.utc(2026, 10, 16, 15, 1, 30));

      final old = Map<String, dynamic>.of(fixtureMap('services', 'rezervasyon'))..remove('rezervasyonBitis')..remove('sunucuZamani');
      final fromItems = CartMappers.cart(old, expiresAt: DateTime.utc(2030));
      expect(fromItems.expiresAt, DateTime.utc(2026, 10, 16, 15, 5));
      expect(fromItems.serverTime, isNull);

      final bare = {
        ...old,
        'kalemler': [for (final k in rows(old['kalemler'])) Map<String, dynamic>.of(k)..remove('rezervasyonBitis')],
      };
      expect(CartMappers.cart(bare, expiresAt: DateTime.utc(2030)).expiresAt, DateTime.utc(2030));
      expect(CartMappers.cart(bare).expiresAt, isNull);
    });

    test('clear → DELETE rezervasyon (204), kalem silinmez', () async {
      final server = _FakeServer({'DELETE /rezervasyon': (_) => ''});
      final s = LiveCartService(await server.client(), tracker: LivePaymentTracker());
      expect(await s.clear(), isA<Success<void>>());
      expect(server.calls.map((c) => '${c.method} ${c.path}'), ['DELETE /rezervasyon']);
    });

    for (final code in const [404, 405]) {
      test('clear: DELETE rezervasyon $code → kalem kalem silme', () async {
        final server = _FakeServer({
          'DELETE /rezervasyon': (_) => Status(code),
          'GET /rezervasyon': (_) => fixture('services', 'rezervasyon'),
          'DELETE /rezervasyon/kalem/01931000-0000-7000-8000-000000000502': (_) => '',
        });
        final s = LiveCartService(await server.client(), tracker: LivePaymentTracker());
        expect(await s.clear(), isA<Success<void>>());
        expect(server.of('DELETE', '/rezervasyon/kalem/01931000-0000-7000-8000-000000000502'), hasLength(1));
      });
    }

    test('clear: başka hata (409) olduğu gibi döner', () async {
      final server = _FakeServer({'DELETE /rezervasyon': (_) => const Status(409)});
      final r = await LiveCartService(await server.client(), tracker: LivePaymentTracker()).clear();
      expect((r as Failure).error, isA<ConflictException>());
      expect(server.of('GET', '/rezervasyon'), isEmpty);
    });
  });

  group('Etkinlik / ana sayfa / arama', () {
    test('kategoriId doğrudan; yoksa ad eşlemesi; kategoriTipi süzgeci', () {
      expect(ContentMappers.categoryId({'kategoriId': 'k-9', 'kategoriAdi': 'X'}, {'X': 'k-1'}), 'k-9');
      expect(ContentMappers.categoryId({'kategoriAdi': 'X'}, {'X': 'k-1'}), 'k-1');
      expect(ContentMappers.categoryId({'kategoriAdi': 'X', 'kategoriKodu': 'KOD'}, const {}), 'KOD');
      expect(ContentMappers.isEventProgram({'kategoriTipi': 'ETKINLIK'}), isTrue);
      expect(ContentMappers.isEventProgram({'kategoriTipi': 'KURS'}), isFalse);
      expect(ContentMappers.isEventProgram(const {}), isTrue);
      final item = ContentMappers.eventItem(rows(fixtureMap('content', 'programlar')['kayitlar']).first);
      expect(item.categoryId, '01a216ae-dbbf-7d49-801f-c91bffac4049');
    });

    test('basvuruDurumu → applicationStatus', () {
      expect(ContentMappers.applicationStatus('YOK'), 'none');
      expect(ContentMappers.applicationStatus('SEPETTE'), 'applied');
      expect(ContentMappers.applicationStatus('BEKLEMEDE'), 'applied');
      expect(ContentMappers.applicationStatus('ONAYLANDI'), 'applied');
      expect(ContentMappers.applicationStatus('BEKLEME_LISTESI'), 'waitlisted');
      expect(ContentMappers.applicationStatus('IPTAL'), 'none');
      expect(ContentMappers.applicationStatus(null), 'none');
      final d = ContentMappers.eventDetail({...fixtureMap('content', 'program_detay'), 'basvuruDurumu': 'BEKLEME_LISTESI'});
      expect(d.isWaitlisted, isTrue);
      expect(d.placeId, 'sarialan');
    });

    test('feed/home/search: kategoriTipi ETKINLIK olmayan program elenir; eski sunucu (alan yok) etkilenmez', () async {
      final list = fixtureMap('content', 'programlar');
      final mixed = {
        ...list,
        'kayitlar': [
          ...rows(list['kayitlar']),
          {...rows(list['kayitlar']).first, 'id': 'kurs-1', 'ad': 'Yüzme Kursu', 'kategoriTipi': 'KURS'},
        ],
      };
      final live = _FakeServer({
        'GET /kategoriler': (_) => fixture('content', 'kategoriler'),
        'GET /programlar': (_) => mixed,
        'GET /tesisler': (_) => fixture('content', 'tesisler'),
        'GET /icerik/anasayfa': (_) => fixture('content', 'anasayfa'),
      });
      final client = await live.client();
      final feed = await LiveEventService(client).feed(from: DateTime(2026, 10, 1), to: DateTime(2026, 12, 31));
      final events = (feed as Success).data.items;
      expect(events.map((e) => e.id), isNot(contains('kurs-1')));
      expect(events, hasLength(3));

      final search = await LiveSearchService(client).search('x', types: ['event']);
      expect((search as Success).data.where((r) => r.type == SearchResultType.event).map((r) => r.id), isNot(contains('kurs-1')));

      final home = await LiveHomeService(client).home();
      final homeEvents = (home as Success).data.events;
      expect(homeEvents.map((e) => e.id), isNot(contains('kurs-1')));
      expect(homeEvents, hasLength(3));
    });
  });

  group('Yerler', () {
    test('nearby → GET tesisler/yakinimda?enlem&boylam&yaricapKm; uzaklikMetre sunucudan', () async {
      final server = _FakeServer({'GET /tesisler/yakinimda': (_) => fixture('content', 'tesisler_yakinimda')});
      final r = await LivePlaceService(await server.client()).nearby(lat: 40.2238, lng: 29.0052);
      final q = server.of('GET', '/tesisler/yakinimda').single.queryParameters;
      expect(q['enlem'], 40.2238);
      expect(q['boylam'], 29.0052);
      expect(q['yaricapKm'], LivePlaceService.radiusKm);
      final list = (r as Success).data;
      expect(list.map((p) => p.id), ['millet-gsm', 'fethiye-spor-kompleksi']);
      expect(list.last.distanceMeters, 2010);
      expect(server.of('GET', '/tesisler'), isEmpty);
    });

    test('nearby: yakinimda 404 → tesisler + istemci haversine', () async {
      final server = _FakeServer({'GET /tesisler': (_) => fixture('content', 'tesisler')});
      final r = await LivePlaceService(await server.client()).nearby(lat: 40.2238, lng: 29.0052);
      expect(server.of('GET', '/tesisler/yakinimda'), hasLength(1));
      final list = (r as Success).data;
      expect(list.map((p) => p.id), ['millet-gsm', 'fethiye-spor-kompleksi']);
      expect(list.first.distanceMeters, 0);
      expect(list.last.distanceMeters, inInclusiveRange(1900, 2100));
      expect(PlaceMappers.nearbyItem({'slug': 's', 'ad': 'A'}).distanceMeters, isNull);
    });
  });

  group('Cihaz token', () {
    test('registerToken → POST cihazlar/token; unregisterToken → DELETE {token}; 404 olduğu gibi', () async {
      final server = _FakeServer({'POST /cihazlar/token': (_) => '', 'DELETE /cihazlar/token': (_) => ''});
      final svc = LiveDeviceService(await server.client());
      expect(await svc.registerToken(platform: 'ANDROID', token: 'fcm-1', appVersion: '1.2.3'), isA<Success<void>>());
      expect(server.of('POST', '/cihazlar/token').single.data, {'platform': 'ANDROID', 'token': 'fcm-1', 'uygulamaSurumu': '1.2.3'});
      expect(await svc.unregisterToken('fcm-1'), isA<Success<void>>());
      expect(server.of('DELETE', '/cihazlar/token').single.data, {'token': 'fcm-1'});

      final missing = await LiveDeviceService(await _FakeServer({}).client()).unregisterToken('x');
      expect((missing as Failure).error, isA<NotFoundException>());
    });
  });
}
