import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_story_service.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

Object? _fixture(String name) => jsonDecode(File('assets/live_fixtures/content/$name.json').readAsStringSync());

Map<String, Object?> _page(List<Object?> rows) => {'kayitlar': rows, 'toplam': rows.length, 'sayfa': 1, 'boyut': rows.length};

Map<String, Object?> _deal(String id, String brand) => {
  'id': id,
  'baslik': '$brand indirimi',
  'kategori': 'YEMEK',
  'indirimEtiketi': '%20',
  'isOrtagi': {'ad': brand},
};

Map<String, Object?> _program(String id, String place, String branch, {String opened = '2026-11-29T21:00:00Z', String kod = 'ACIK', String doluluk = 'YER_VAR'}) => {
  'id': id,
  'ad': '$place – $branch – 5. Dönem',
  'tesisAdi': place,
  'baslangicTarihi': '2027-01-30',
  'bitisTarihi': '2027-02-21',
  'kayitDurumu': {'kod': kod, 'satisBaslangici': opened},
  'doluluk': doluluk,
};

/// Sahte canlı sunucu: yol → gövde; tanımsız yol 404. Kaydı açık program sorgusu (`sadeceKayitAcik`) ayrı anahtarla
/// (`GET /programlar?kayit`): etkinliklerle aynı uçtur.
Future<(DioClient, CacheStore, List<RequestOptions>)> _server(Map<String, Object? Function()> routes) async {
  SharedPreferences.setMockInitialValues({});
  final cache = await CacheStore.create();
  final calls = <RequestOptions>[];
  final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls.add(o);
          final open = o.queryParameters['sadeceKayitAcik'] == true;
          final route = routes['${o.method} ${o.path}${open ? '?kayit' : ''}'];
          if (route == null) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404, 'kod': 'yok'}),
              ),
            );
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: route()), true);
        },
      ),
    );
  return (DioClient(dio: dio, cache: cache, envelope: false), cache, calls);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiBackend backend;
  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() {
    backend = ApiConfig.backend;
    ApiConfig.backend = ApiBackend.live;
  });
  tearDown(() => ApiConfig.backend = backend);

  Future<(LiveStoryService, CacheStore, List<RequestOptions>)> service(Map<String, Object? Function()> routes) async {
    final (client, cache, calls) = await _server(routes);
    return (LiveStoryService(client, cache: cache, now: () => DateTime(2026, 10, 16)), cache, calls);
  }

  test('kaynak başına bir halka: fırsatlar, etkinlikler, duyurular; segmentler ilgili ekrana açılır', () async {
    final (svc, _, calls) = await service({
      'GET /firsatlar': () => _page([_deal('o1', 'Kahve Durağı'), _deal('o2', 'Kitapçı')]),
      'GET /programlar': () => _fixture('programlar'),
      'GET /icerik/duyurular': () => _fixture('duyurular'),
    });
    final ring = await svc.ring();
    // Haberler 404 → halka yok.
    expect(ring.map((s) => (s.id, s.kind)), [
      (LiveStoryService.opportunities, 'opportunity'),
      (LiveStoryService.events, 'event'),
      (LiveStoryService.announcements, 'announcement'),
    ]);
    final deals = ring.first;
    expect(deals.slidesSeen, [false, false]);
    expect((deals.icon, deals.seen, deals.unseen), ('tag', false, 2));
    final events = ring[1];
    expect(events.segments, inInclusiveRange(1, LiveStoryService.perSource));
    expect(events.badge, '18', reason: 'en yakın etkinlik 18 Ekim');
    expect(calls.firstWhere((c) => c.path == '/firsatlar').queryParameters['siralama'], 'YENI');

    final deal = ((await svc.detail(LiveStoryService.opportunities)) as Success<Story>).data;
    expect(deal.author, 'app.club');
    expect(deal.publishedAt.isAfter(DateTime.now()), isTrue, reason: 'tarihsiz: yaş yazılmaz');
    expect(deal.slides.map((s) => s.id), ['firsat-o1', 'firsat-o2']);
    final slide = deal.slides.first;
    expect((slide.tag, slide.title, slide.body), ('app.opportunity', 'Kahve Durağı indirimi', 'Kahve Durağı · %20'));
    expect(routeForLink(slide.link!), routeForLink(const AppLink(type: 'opportunity', id: 'o1')));

    final ann = ((await svc.detail(LiveStoryService.announcements)) as Success<Story>).data;
    expect(ann.publishedAt, DateTime.utc(2026, 11, 20, 9).toLocal(), reason: 'en yeni segmentin yayın anı');
    expect(ann.slides.single.publishedAt, DateTime.utc(2026, 11, 20, 9).toLocal());
    expect(ann.slides.single.link, const AppLink(type: 'content', id: 'havuz-bakimi'));
    expect(ann.slides.single.body, 'Fethiye kapalı havuz');

    // Önceki tek hikâye bağlantısı yalnız o segmenti açar.
    final old = ((await svc.detail('firsat-o2')) as Success<Story>).data;
    expect(old.id, 'firsat-o2');
    expect(old.slides.map((s) => s.id), ['firsat-o2']);
  });

  test('okunamayan kaynak atlanır; hiçbiri yoksa halka yok, hikâye bulunamaz', () async {
    final (svc, _, _) = await service({});
    expect(await svc.ring(), isEmpty);
    expect((await svc.detail(LiveStoryService.opportunities)).errorOrNull, isA<NotFoundException>());
    expect((await svc.detail('firsat-o1')).errorOrNull, isA<NotFoundException>());
  });

  test('görülen segment cihazda tutulur; tamamı görülen halka sona geçer', () async {
    final (svc, cache, _) = await service({
      'GET /firsatlar': () => _page([_deal('o1', 'Kahve Durağı'), _deal('o2', 'Kitapçı')]),
      'GET /icerik/duyurular': () => _fixture('duyurular'),
    });
    // Keşfet açılmadan gelen bağlantı: detay halkaları kendisi kurar.
    expect((await svc.detail(LiveStoryService.opportunities)).dataOrNull?.slides.length, 2);

    // Önceki sürümde görülen hikâye kimliği = segment kimliği: görülmüş kalır.
    await svc.markSeen(LiveStoryService.opportunities, 'firsat-o1');
    expect(cache.readList(LiveStoryService.seenKey), ['firsat-o1']);
    var ring = await svc.ring();
    expect(ring.map((s) => s.id), [LiveStoryService.opportunities, LiveStoryService.announcements]);
    expect(ring.map((s) => s.slidesSeen), [
      [true, false],
      [false],
    ]);
    final detail = ((await svc.detail(LiveStoryService.opportunities)) as Success<Story>).data;
    expect(detail.slides.map((s) => s.seen), [true, false]);

    await svc.markSeen(LiveStoryService.opportunities, 'firsat-o2');
    ring = await svc.ring();
    expect(ring.map((s) => (s.id, s.seen)), [
      (LiveStoryService.announcements, false),
      (LiveStoryService.opportunities, true),
    ]);
  });

  test('kaydı açık programlar: en yeni açılan önce, her tesisten biri; tesis halkası yok', () async {
    final (svc, _, calls) = await service({
      'GET /firsatlar': () => _page([_deal('o1', 'Kahve Durağı')]),
      'GET /programlar?kayit': () => _page([
        _program('ace1', 'Acemler BUSKİ', 'Cimnastik'),
        _program('ace2', 'Acemler BUSKİ', 'Güreş', opened: '2026-11-29T20:00:00Z'),
        {..._program('hud', 'Hüdavendigar', 'Kort Kiralama', opened: '2026-12-01T08:00:00Z'), 'kayitModeli': 'SEANS'},
        _program('dolu', 'Fethiye', 'Yüzme', doluluk: 'DOLU'),
        _program('davet', 'Gürsu', 'Yüzme', kod: 'DAVETLI'),
        _program('fet', 'Fethiye', 'Voleybol', opened: '2026-11-10T21:00:00Z'),
      ]),
    });
    final ring = await svc.ring();
    // Etkinlik, haber ve duyuru yok → iki halka; boş sütunlar tesislerle doldurulmaz (15 Ara 2026).
    expect(ring.map((s) => (s.id, s.kind)), [
      (LiveStoryService.opportunities, 'opportunity'),
      (LiveStoryService.registrations, 'registration'),
    ]);
    expect(calls.where((c) => c.path == '/tesisler'), isEmpty);
    expect(calls.firstWhere((c) => c.queryParameters['sadeceKayitAcik'] == true).path, '/programlar');

    // En yeni açılan önce, her tesisten biri; dolu ve davetli program gelmez.
    final open = ((await svc.detail(LiveStoryService.registrations)) as Success<Story>).data;
    expect(open.slides.map((s) => s.id), ['kayit-hud', 'kayit-ace1', 'kayit-fet']);
    final first = open.slides[1];
    expect((first.tag, first.title, first.body, first.ctaLabel), (
      'app.registration',
      'Cimnastik – 5. Dönem',
      'Acemler BUSKİ · 30 Ocak – 21 Şubat',
      'app.register',
    ));
    expect(first.link, const AppLink(type: 'event', id: 'ace1'));
    // Seans seçilerek satılan kort kiralama seans ekranına açılır (tarih ve saat orada seçilir).
    expect(open.slides.first.link, const AppLink(type: 'sessions', id: 'hud'));

  });

  test('etkinlik olan program kayıt halkasında tekrar etmez', () async {
    final event = ((_fixture('programlar')! as Map)['kayitlar'] as List).first as Map;
    final (svc, _, _) = await service({
      'GET /firsatlar': () => _page([_deal('o1', 'Kahve Durağı')]),
      'GET /programlar': () => _fixture('programlar'),
      'GET /programlar?kayit': () => _page([
        {..._program(event['id'] as String, 'Sarıalan', 'Doğa Yürüyüşü'), 'ad': event['ad']},
        _program('hud', 'Hüdavendigar', 'Kort Kiralama'),
      ]),
      'GET /icerik/duyurular': () => _fixture('duyurular'),
    });
    final ring = await svc.ring();
    expect(ring.map((s) => s.id), [
      LiveStoryService.opportunities,
      LiveStoryService.events,
      LiveStoryService.registrations,
      LiveStoryService.announcements,
    ]);
    final open = ((await svc.detail(LiveStoryService.registrations)) as Success<Story>).data;
    expect(open.slides.map((s) => s.id), ['kayit-hud']);
  });

  test('segment görseli ve kartı: yüklenmiş görsel, kategori, spor dalı, ders günleri ve saati', () async {
    final (svc, _, _) = await service({
      'GET /firsatlar': () => _page([
        {
          ..._deal('o1', 'Kahve Durağı'),
          'gorselUrl': '/api/v1/medya/gorsel-o1/icerik',
          'isOrtagi': {'ad': 'Kahve Durağı', 'logoMetni': 'KD'},
          'kullanimModeli': 'KASADA_QR',
          'bitisAni': '2027-06-30T20:59:00Z',
        },
        _deal('o2', 'Kitap Evi'),
      ]),
      'GET /programlar?kayit': () => _page([
        {
          ..._program('yuz', 'Fethiye', 'Yüzme'),
          'sporDaliSlug': 'yuzme',
          'kategoriAdi': 'Yüzme Spor Okulu',
          'kapakMedyaId': 'kapak-yuz',
          'minYas': 6,
          'maksYas': 13,
          'seansGunleri': [4, 2],
          'seansSaatleri': [
            {'gun': 2, 'baslangic': '08:00:00', 'bitis': '10:00:00'},
            {'gun': 4, 'baslangic': '16:00:00', 'bitis': '18:00:00'},
          ],
        },
        {
          ..._program('gur', 'Acemler', 'Güreş', opened: '2026-11-28T21:00:00Z'),
          'sporDaliSlug': 'gures',
          'dersGunleri': [6],
          'baslangicSaati': '09:30:00',
        },
      ]),
    });
    await svc.ring();
    Future<List<StorySlide>> slides(String id) async => ((await svc.detail(id)) as Success<Story>).data.slides;

    final deals = await slides(LiveStoryService.opportunities);
    expect((deals[0].art, deals[0].motif, deals[0].stamp), ('deal', 'YEMEK', '%20'));
    // Fırsat kartı: iş ortağı ve logosu, kategori ikonu, kullanım ve son gün.
    expect((deals[0].label, deals[0].logo, deals[0].icon, deals[0].usage), ('Kahve Durağı', 'KD', 'food', 'qr'));
    expect(deals[0].endsAt, DateTime.utc(2027, 6, 30, 20, 59).toLocal());
    expect((deals[1].usage, deals[1].endsAt), ('code', null));
    expect(deals[0].tone, inInclusiveRange(1, 6));
    expect(deals[0].imageUrl, endsWith('/api/v1/medya/gorsel-o1/icerik'));
    expect(deals[1].imageUrl, isNull);

    final courses = await slides(LiveStoryService.registrations);
    // Ders kartı: dal, ilk seansın saati, ders günleri (1 Pzt … 7 Paz), kurs adı ve yaş aralığı.
    // İki ayrı saatte grup: en erken başlangıç–en geç bitiş, "arası" işaretli; seans listesi yoksa programın saati.
    expect([for (final c in courses) (c.art, c.motif, c.stamp, c.manySlots, c.label, c.minAge, c.maxAge)], [
      ('registration', 'yuzme', '08:00–18:00', true, 'Yüzme Spor Okulu', 6, 13),
      ('registration', 'gures', '09:30', false, '', null, null),
    ]);
    expect([for (final c in courses) c.weekdays], [
      [2, 4],
      [6],
    ]);
    expect(courses[0].imageUrl, contains('/medya/kapak-yuz/icerik'));
    expect(courses[1].imageUrl, isNull);
  });

  test('ilgi alanı seçildiyse uyan fırsat, etkinlik ve kurs önce gelir; seçim yoksa ya da okunamazsa sıra aynı', () async {
    final routes = <String, Object? Function()>{
      'GET /firsatlar': () => _page([
        _deal('o1', 'Kahve Durağı'),
        _deal('o2', 'Burger Evi'),
        _deal('o3', 'Pide Salonu'),
        {..._deal('o4', 'Sinema'), 'kategori': 'EGLENCE'},
      ]),
      'GET /programlar': () => _fixture('programlar'),
      'GET /programlar?kayit': () => _page([
        {..._program('ace', 'Acemler', 'Cimnastik'), 'sporDaliSlug': 'cimnastik'},
        {..._program('fet', 'Fethiye', 'Voleybol', opened: '2026-11-28T21:00:00Z'), 'sporDaliSlug': 'voleybol'},
        {..._program('hud', 'Hüdavendigar', 'Yüzme', opened: '2026-11-27T21:00:00Z'), 'sporDaliSlug': 'yuzme'},
        {..._program('git', 'Kültür Merkezi', 'Gitar', opened: '2026-11-01T21:00:00Z'), 'kategoriAdi': 'Gitar Kursu'},
      ]),
    };
    Future<Map<String, List<String>>> pick(Future<Set<String>> Function()? interests) async {
      final (client, cache, calls) = await _server(routes);
      final svc = LiveStoryService(client, cache: cache, now: () => DateTime(2026, 10, 16), interests: interests);
      final ring = await svc.ring();
      expect(calls.firstWhere((c) => c.path == '/firsatlar').queryParameters['boyut'], LiveStoryService.candidates);
      return {
        for (final s in ring) s.id: [for (final slide in ((await svc.detail(s.id)) as Success<Story>).data.slides) slide.id],
        'badge': [ring.firstWhere((s) => s.id == LiveStoryService.events).badge],
      };
    }

    const e1 = 'etkinlik-0193a000-0000-7000-8000-000000000001', e2 = 'etkinlik-0193a000-0000-7000-8000-000000000002';
    const e3 = 'etkinlik-0193a000-0000-7000-8000-000000000003';
    final plain = await pick(null);
    expect(plain[LiveStoryService.opportunities], ['firsat-o1', 'firsat-o2', 'firsat-o3']);
    expect(plain[LiveStoryService.events], [e1, e2, e3]);
    expect(plain[LiveStoryService.registrations], ['kayit-ace', 'kayit-fet', 'kayit-hud']);
    expect(await pick(() async => throw Exception('uç yayında değil')), plain, reason: 'okunamayan seçim sırayı bozmaz');

    // Müzik: Eğlence fırsatı ve gitar kursu öne; kariyer: kariyer atölyesi en yakın etkinliğin önüne (takvimde onun günü).
    final liked = await pick(() async => {'muzik', 'KARIYER'});
    expect(liked[LiveStoryService.opportunities], ['firsat-o4', 'firsat-o1', 'firsat-o2']);
    expect(liked[LiveStoryService.events], [e2, e1, e3]);
    expect(liked['badge'], ['22']);
    expect(liked[LiveStoryService.registrations], ['kayit-git', 'kayit-ace', 'kayit-fet']);
  });

  test('aynı anda açılan çok sayıda program: Kayıt açık sunucu sırasını korur', () async {
    final (svc, _, _) = await service({
      'GET /programlar?kayit': () => _page([for (var i = 0; i < 50; i++) _program('p$i', 'Tesis $i', 'Yüzme')]),
    });
    await svc.ring();
    final open = ((await svc.detail(LiveStoryService.registrations)) as Success<Story>).data;
    expect(open.slides.map((s) => s.id), ['kayit-p0', 'kayit-p1', 'kayit-p2']);
  });

  test('etkinlik takviminde günü, haber ve duyuru kendi sahnesini alır', () async {
    final (svc, _, _) = await service({
      'GET /programlar': () => _fixture('programlar'),
      'GET /icerik/duyurular': () => _fixture('duyurular'),
    });
    final ring = await svc.ring();
    final events = ((await svc.detail(LiveStoryService.events)) as Success<Story>).data.slides;
    expect(events.map((e) => e.art).toSet(), {'event'});
    expect(events.first.stamp, ring.firstWhere((s) => s.id == LiveStoryService.events).badge);
    expect(events.first.startsAt?.day, int.parse(events.first.stamp));
    final notices = ((await svc.detail(LiveStoryService.announcements)) as Success<Story>).data.slides;
    expect(notices.map((e) => e.art).toSet(), {'announcement'});
  });
}
