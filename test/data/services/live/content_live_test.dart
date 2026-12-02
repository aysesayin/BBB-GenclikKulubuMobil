import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_event_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_place_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_search_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/content_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/place_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Object? fixture(String name) => jsonDecode(File('assets/live_fixtures/content/$name.json').readAsStringSync());
Map<String, dynamic> fixtureMap(String name) => (fixture(name) as Map).cast<String, dynamic>();
List<Map<String, dynamic>> fixtureList(String name) => [for (final e in fixture(name) as List) (e as Map).cast<String, dynamic>()];
List<Map<String, dynamic>> programs() => [for (final e in fixtureMap('programlar')['kayitlar'] as List) (e as Map).cast<String, dynamic>()];

/// Sahte canlı sunucu: yol → gövde. İstekleri kaydeder (path + query + header doğrulaması için).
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
          if (route == null) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404, 'kod': 'yok'}),
              ),
            );
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: route(o)), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  RequestOptions call(String path) => calls.firstWhere((c) => c.path == path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ContentMappers', () {
    test('ProgramOzetDto → EventItem (tarih+saat, kategori id, kontenjan, bekleme)', () {
      final list = programs();
      final cats = {for (final c in fixtureList('kategoriler').where(ContentMappers.isEventCategory)) c['ad'] as String: c['id'] as String};
      final hike = ContentMappers.eventItem(list[0], categoryIds: cats);
      expect(hike.id, '0193a000-0000-7000-8000-000000000001');
      expect(hike.categoryId, '01a216ae-dbbf-7d49-801f-c91bffac4049');
      expect(hike.categoryLabel, 'Doğa Yürüyüşü');
      expect(hike.startsAt, DateTime(2026, 10, 18, 8, 30));
      expect(hike.endsAt, DateTime(2026, 10, 18, 14));
      expect(hike.placeName, 'Sarıalan Buluşma Noktası');
      expect((hike.capacity, hike.attendeeCount), (50, 34));
      expect(hike.checkInBuan, 300);
      expect(hike.icon, 'mountain');
      expect(hike.tags, ['Ücretsiz']);
      expect(hike.waitlistOpen, isFalse);

      final robot = ContentMappers.eventItem(list[1], categoryIds: cats);
      expect(robot.isFull, isTrue);
      expect(robot.waitlistOpen, isTrue);
      expect(robot.tags, ['DOLU']);
      expect(robot.checkInBuan, isNull);
    });

    test('ProgramDetayDto → EventDetail', () {
      final d = ContentMappers.eventDetail(fixtureMap('program_detay'));
      expect(d.title, 'Uludağ Doğa Yürüyüşü');
      expect(d.price, 120.5);
      expect(d.priceNote, contains('50'));
      expect((d.ageMin, d.ageMax), (16, 30));
      expect(d.placeNote, 'Teleferik Sarıalan istasyonu çıkışı');
      expect(d.placeId, 'sarialan');
      expect(d.program, 'Sarıalan–Kirazlıyayla parkuru, 12 km.');
      expect(d.waitlistOpen, isTrue);
      expect(d.applicationStatus, 'none');
      expect(d.attendees, isEmpty);
      expect(d.quota, isNull);
      expect(d.coverUrl, isNull);
    });

    test('kapak: kapakMedyaId, yoksa vitrindeki ilk kullanılabilir görsel (YouTube hariç) → herkese açık medya adresi', () {
      final base = fixtureMap('program_detay');
      expect(
        ContentMappers.eventDetail({...base, 'kapakMedyaId': 'm-kapak'}).coverUrl,
        '${ApiConfig.liveBaseUrl}/medya/m-kapak/icerik',
      );
      final vitrin = {
        ...base,
        'medya': [
          {'tip': 'YOUTUBE', 'medyaId': null, 'youtubeVideoKimligi': 'abc', 'kullanilabilirMi': true},
          {'tip': 'GORSEL', 'medyaId': 'm-gizli', 'kullanilabilirMi': false},
          {'tip': 'GORSEL', 'medyaId': 'm-2', 'kullanilabilirMi': true},
        ],
      };
      expect(ContentMappers.eventDetail(vitrin).coverUrl, '${ApiConfig.liveBaseUrl}/medya/m-2/icerik');
    });

    test('overlaps: tarih aralığı süzgeci', () {
      final p = programs()[2]; // 24–26 Kasım
      expect(ContentMappers.overlaps(p, DateTime(2026, 11, 26), DateTime(2026, 11, 30)), isTrue);
      expect(ContentMappers.overlaps(p, DateTime(2026, 11, 27), DateTime(2026, 11, 30)), isFalse);
      expect(ContentMappers.overlaps(p, DateTime(2026, 11, 1), DateTime(2026, 11, 24)), isTrue);
    });
  });

  group('PlaceMappers / HomeContentMappers', () {
    test('TesisDetayDto → PlaceDetail (slug kimlik, hizmetler → amenities, galeri)', () {
      final p = PlaceMappers.detail(fixtureMap('tesis_detay'));
      expect(p.id, 'fethiye-spor-kompleksi');
      expect(p.kind, 'facility');
      expect(p.categoryLabel, 'Yüzme · Tenis');
      expect(p.amenities, ['Kapalı Havuz', 'Tenis Kortu']);
      expect(p.gallery.length, 2);
      expect(p.gallery.first.url, startsWith('https://'));
      // Web `guvenliGorsel`: https ya da site içi göreli yol (site adresine tamamlanır); diğerleri gösterilmez.
      final mixed = PlaceMappers.detail({
        ...fixtureMap('tesis_detay'),
        'gorseller': ['/api/v1/medya/m1/icerik', 'http://eski.example/x.jpg', '//cdn.example/y.jpg', 'javascript:alert(1)'],
      });
      expect(mixed.gallery.map((g) => g.url), ['${ApiConfig.liveSiteUrl}/api/v1/medya/m1/icerik']);
      expect((p.lat, p.lng), (40.2129, 28.9861));
      expect(p.checkInEnabled, isFalse);
      expect(p.hours, isEmpty);
    });

    test('anasayfa blokları → banner (yalnız slider/duyuru/haber/kurs/cta)', () {
      final b = HomeContentMappers.bannersFromPage(fixtureMap('anasayfa'));
      expect(b.length, 2);
      expect(b[0].kicker, 'DUYURU');
      expect(b[0].title, 'Gençlik Kampı kayıtları açıldı');
      expect(b[0].ctaLabel, 'Yerini ayırt');
      expect(b[0].link.type, 'announcement');
      expect(b[1].tone, 'event');
      expect(b[1].link.type, 'event');
      expect(b[1].link.id, '0193a000-0000-7000-8000-000000000001');
    });

    test('haversine', () {
      expect(PlaceMappers.distanceMeters(40.2129, 28.9861, 40.2129, 28.9861), 0);
      expect(PlaceMappers.distanceMeters(40.2129, 28.9861, 40.2238, 29.0052), inInclusiveRange(1900, 2100));
    });
  });

  group('LiveEventService', () {
    test('feed: kategoriler + programlar?tip=ETKINLIK&kategoriId, tarihe göre süzer ve sıralar', () async {
      final server = _FakeServer({'GET /kategoriler': (_) => fixture('kategoriler'), 'GET /programlar': (_) => fixture('programlar')});
      final svc = LiveEventService(await server.client());
      final r = await svc.feed(from: DateTime(2026, 10, 1), to: DateTime(2026, 10, 31), categoryId: 'kat-1');
      final q = server.call('/programlar').queryParameters;
      expect(q['tip'], 'ETKINLIK');
      expect(q['kategoriId'], 'kat-1');
      expect(q['boyut'], LiveEventService.pageSize);
      final feed = (r as Success).data;
      expect(feed.categories.map((c) => c.label), ['Doğa Yürüyüşü', 'Gençlik Kampı', 'Kariyer Atölyeleri']);
      expect(feed.items.map((e) => e.title), ['Uludağ Doğa Yürüyüşü', 'Arduino ile ilk robotun']);
    });

    test('apply: sepeti boşalt → POST rezervasyon (grup, form, onay, beyan) → onayla (Idempotency-Key) → applied', () async {
      final server = _FakeServer({
        'GET /rezervasyon': (_) => {
          'kalemler': [
            {'id': 'eski-kalem'},
          ],
        },
        'DELETE /rezervasyon/kalem/eski-kalem': (_) => null,
        'GET /profil': (_) => {'id': 'ben'},
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'POST /rezervasyon/onayla': (_) => fixture('rezervasyon_onayla'),
      });
      final svc = LiveEventService(await server.client());
      final r = await svc.apply(
        const ApplicationSubmission(
          programId: '0193a000-0000-7000-8000-000000000001',
          participantId: 'cocuk-1',
          groupId: 'grp-1',
          answers: {'VELI_TELEFONU': '05550000000', 'soru:q1': 'EVET'},
          consents: {'mad-1': 'hash-1'},
          health: true,
          parentConsent: true,
        ),
        idempotencyKey: 'idem-1',
      );
      final order = server.calls.map((c) => '${c.method} ${c.path}').toList();
      expect(order.indexOf('DELETE /rezervasyon/kalem/eski-kalem'), lessThan(order.indexOf('POST /rezervasyon')));
      expect(server.call('/rezervasyon').method, 'GET');
      final hold = server.calls.firstWhere((c) => c.method == 'POST' && c.path == '/rezervasyon');
      expect(hold.data, {
        'programId': '0193a000-0000-7000-8000-000000000001',
        'cocukId': 'cocuk-1',
        'grupId': 'grp-1',
        'beyanlar': {'SAGLIK_BEYANI': 'true', 'VELI_IZNI': 'true'},
        'basvuruYanitlari': {'VELI_TELEFONU': '05550000000', 'soru:q1': 'EVET'},
        'onayKabulleri': {'mad-1': 'hash-1'},
      });
      final confirm = server.call('/rezervasyon/onayla');
      expect(confirm.headers['Idempotency-Key'], 'idem-1');
      expect(confirm.data, {'beklemeyeDus': false, 'bakiyeKullan': false});
      expect((r as Success).data.status, 'applied');
    });

    test('apply: bekleme onayıyla KONTENJAN_DOLDU + beklemeSirasi → waitlisted; yer tut hatası olduğu gibi döner', () async {
      final server = _FakeServer({
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'POST /rezervasyon/onayla': (_) => fixture('rezervasyon_onayla_bekleme'),
      });
      const sub = ApplicationSubmission(programId: '0193a000-0000-7000-8000-000000000002', participantId: 'ben', waitlistConsent: true);
      final r = await LiveEventService(await server.client()).apply(sub, idempotencyKey: 'k');
      expect(server.call('/rezervasyon/onayla').data, {'beklemeyeDus': true, 'bakiyeKullan': false});
      expect((r as Success).data.status, 'waitlisted');

      final fail = await LiveEventService(await _FakeServer({}).client()).apply(sub.copyWith(programId: 'x'), idempotencyKey: 'k');
      expect((fail as Failure).error, isA<NotFoundException>());
    });

    test('apply: ücretli etkinlik (TAMAMLANDI + odemeBekliyor) → paymentPending + kayıt kimliği', () async {
      final paid = Map<String, dynamic>.from(fixtureMap('rezervasyon_onayla'));
      final kalem = Map<String, dynamic>.from((paid['kalemler'] as List).single as Map)
        ..['odemeBekliyor'] = true
        ..['tutar'] = 120.5;
      final server = _FakeServer({
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'POST /rezervasyon/onayla': (_) => {...paid, 'kalemler': [kalem]},
      });
      final r = await LiveEventService(await server.client()).apply(
        const ApplicationSubmission(programId: '0193a000-0000-7000-8000-000000000001', participantId: 'ben'),
        idempotencyKey: 'k',
      );
      final data = (r as Success<EventApplyResult>).data;
      expect(data.status, 'paymentPending');
      expect(data.registrationId, '01943000-0000-7000-8000-000000000001');
    });

    test('apply: onay başarısızsa tutulan kalem bırakılır', () async {
      final server = _FakeServer({
        'POST /rezervasyon': (_) => fixture('rezervasyon_yer_tut'),
        'DELETE /rezervasyon/kalem/${fixtureMap('rezervasyon_yer_tut')['kalemId']}': (_) => null,
      });
      final r = await LiveEventService(await server.client()).apply(
        const ApplicationSubmission(programId: 'p', participantId: 'ben'),
        idempotencyKey: 'k',
      );
      expect(r, isA<Failure<EventApplyResult>>());
      expect(server.calls.where((c) => c.method == 'DELETE'), hasLength(1));
    });
  });

  group('LivePlaceService / LiveSearchService', () {
    test('nearby: tesisler → koordinatsızlar elenir, mesafeye göre sıralı', () async {
      final server = _FakeServer({'GET /tesisler': (_) => fixture('tesisler')});
      final r = await LivePlaceService(await server.client()).nearby(lat: 40.2238, lng: 29.0052);
      final list = (r as Success).data;
      expect(list.map((p) => p.id), ['millet-gsm', 'fethiye-spor-kompleksi']);
      expect(list.first.distanceMeters, 0);
      expect(list.last.categoryLabel, 'Yüzme · Tenis');
    });

    test('detail: GET tesisler/{slug}', () async {
      final server = _FakeServer({'GET /tesisler/fethiye-spor-kompleksi': (_) => fixture('tesis_detay')});
      final r = await LivePlaceService(await server.client()).detail('fethiye-spor-kompleksi');
      expect((r as Success).data.name, 'Fethiye Spor Kompleksi');
    });

    test('search: programlar?arama + tesisler?arama birleşir; popular boş', () async {
      final server = _FakeServer({'GET /programlar': (_) => fixture('programlar'), 'GET /tesisler': (_) => fixture('tesisler')});
      final svc = LiveSearchService(await server.client());
      final r = await svc.search('ulu');
      expect(server.call('/programlar').queryParameters['arama'], 'ulu');
      expect(server.call('/programlar').queryParameters['tip'], 'ETKINLIK');
      expect(server.call('/tesisler').queryParameters['arama'], 'ulu');
      final items = (r as Success).data;
      expect(items.where((i) => i.type == SearchResultType.event).length, 3);
      expect(items.where((i) => i.type == SearchResultType.place).length, 3);
      expect(items.first.subtitle, '18.10 · Sarıalan Buluşma Noktası · Ücretsiz');
      expect(((await svc.popular()) as Success).data, isEmpty);

      final onlyPlaces = await svc.search('x', types: ['place']);
      expect((onlyPlaces as Success).data.every((i) => i.type == SearchResultType.place), isTrue);
    });
  });

  group('LiveHomeService (yalnız canlı)', () {
    test('mock çağrılmaz; banners/events/nearby/kısayollar canlıdan, demo blokları boş', () async {
      final live = _FakeServer({
        'GET /icerik/anasayfa': (_) => fixture('anasayfa'),
        'GET /programlar': (_) => fixture('programlar'),
        'GET /tesisler': (_) => fixture('tesisler'),
        'GET /spor-dallari': (_) => fixture('spor_dallari'),
      });
      final svc = LiveHomeService(
        await live.client(),
        currentUser: () => const SessionUser(id: 'u1', firstName: 'Deniz', lastName: 'Kaya'),
        unreadCount: () async => 2,
      );
      final feed = ((await svc.home()) as Success).data;

      // Demo bloklar canlıda yok
      expect(feed.wallet, isNull);
      expect(feed.tasks, isEmpty);
      expect(feed.stories, isEmpty);
      expect(feed.deals, isEmpty);
      expect(feed.league, isNull);

      // Oturum + bildirim
      expect(feed.user?.firstName, 'Deniz');
      expect(feed.unreadCount, 2);

      // Canlı bloklar
      expect(feed.banners.map((b) => b.title), ['Gençlik Kampı kayıtları açıldı', 'Uludağ Doğa Yürüyüşü']);
      expect(feed.events.map((e) => e.title), ['Uludağ Doğa Yürüyüşü', 'Arduino ile ilk robotun', 'Gençlik Kampı - Göknükbelen']);
      expect(feed.nearby?.placeId, 'fethiye-spor-kompleksi');
      expect(feed.nearby?.moreCount, 2);
      expect(live.call('/programlar').queryParameters['sadeceKayitAcik'], true);
      expect(live.call('/tesisler').queryParameters['boyut'], LiveHomeService.nearbyCount);

      // Kısayollar = aktif spor dalları; yüzme → havuzlar, diğerleri → spor okulları
      expect(feed.shortcuts.map((s) => s.label), ['Tenis', 'Yüzme', 'Basketbol']);
      expect(feed.shortcuts.map((s) => s.link.type), ['sportsSchools', 'pools', 'sportsSchools']);
      expect(feed.shortcuts.map((s) => s.icon), ['tennis', 'pool', 'ball']);
    });

    test('misafir: ad yok, bildirim sayısı sorulmaz', () async {
      var asked = false;
      final live = _FakeServer({'GET /programlar': (_) => fixture('programlar')});
      final svc = LiveHomeService(await live.client(), unreadCount: () async {
        asked = true;
        return 5;
      });
      final feed = ((await svc.home()) as Success).data;
      expect(feed.user, isNull);
      expect(feed.unreadCount, 0);
      expect(asked, isFalse);
    });

    test('anasayfa blokları boşsa duyurular; bir blok hatalıysa yalnız o boş kalır', () async {
      final live = _FakeServer({
        'GET /icerik/anasayfa': (_) => {'baslik': 'Anasayfa', 'bloklar': <Object>[]},
        'GET /icerik/duyurular': (_) => fixture('duyurular'),
      });
      final r = await LiveHomeService(await live.client()).home();
      final feed = (r as Success).data;
      expect(feed.banners.single.title, 'Havuz bakımı: 1-3 Aralık kapalı');
      expect(live.call('/icerik/duyurular').queryParameters['limit'], LiveHomeService.announcementLimit);
      expect(feed.events, isEmpty);
      expect(feed.nearby, isNull);
      expect(feed.shortcuts, isEmpty);
    });

    test('hiçbir canlı çağrı yanıt vermezse hata döner (demo akışına düşülmez)', () async {
      final live = _FakeServer({});
      final r = await LiveHomeService(await live.client()).home();
      expect(r, isA<Failure<Object?>>());
    });
  });
}
