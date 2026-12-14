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

/// Sahte canlı sunucu: yol → gövde; tanımsız yol 404.
Future<(DioClient, CacheStore, List<RequestOptions>)> _server(Map<String, Object? Function()> routes) async {
  SharedPreferences.setMockInitialValues({});
  final cache = await CacheStore.create();
  final calls = <RequestOptions>[];
  final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))
    ..interceptors.add(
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

  test('halkalar: fırsat, etkinlik, duyuru sırayla harmanlanır; hikâye ilgili ekrana açılır', () async {
    final (svc, _, calls) = await service({
      'GET /firsatlar': () => _page([_deal('o1', 'Kahve Durağı'), _deal('o2', 'Kitapçı')]),
      'GET /programlar': () => _fixture('programlar'),
      'GET /icerik/duyurular': () => _fixture('duyurular'),
    });
    final ring = await svc.ring();
    expect(ring.map((s) => s.id).take(3), ['firsat-o1', startsWith('etkinlik-'), 'ann-havuz-bakimi']);
    expect(ring.first.label, 'Kahve Durağı');
    expect(ring.first.icon, 'tag');
    expect(ring.length, lessThanOrEqualTo(LiveStoryService.maxStories));
    expect(calls.firstWhere((c) => c.path == '/firsatlar').queryParameters['siralama'], 'YENI');

    final deal = ((await svc.detail('firsat-o1')) as Success<Story>).data;
    expect(deal.author, 'app.club');
    expect(deal.publishedAt.isAfter(DateTime.now()), isTrue, reason: 'tarihsiz: yaş yazılmaz');
    final slide = deal.slides.single;
    expect((slide.tag, slide.title, slide.body), ('app.opportunity', 'Kahve Durağı indirimi', 'Kahve Durağı · %20'));
    expect(routeForLink(slide.link!), routeForLink(const AppLink(type: 'opportunity', id: 'o1')));

    final ann = ((await svc.detail('ann-havuz-bakimi')) as Success<Story>).data;
    expect(ann.publishedAt, DateTime(2026, 11, 20, 9));
    expect(ann.slides.single.link, const AppLink(type: 'content', id: 'havuz-bakimi'));
    expect(ann.slides.single.body, 'Fethiye kapalı havuz');
  });

  test('okunamayan kaynak atlanır; hiçbiri yoksa halka yok, hikâye bulunamaz', () async {
    final (svc, _, _) = await service({});
    expect(await svc.ring(), isEmpty);
    expect((await svc.detail('firsat-o1')).errorOrNull, isA<NotFoundException>());
  });

  test('görülen hikâye cihazda tutulur ve sona geçer; bağlantıyla doğrudan açılan hikâye de bulunur', () async {
    final (svc, cache, _) = await service({
      'GET /firsatlar': () => _page([_deal('o1', 'Kahve Durağı'), _deal('o2', 'Kitapçı')]),
    });
    // Keşfet açılmadan gelen bağlantı: detay halkaları kendisi kurar.
    expect((await svc.detail('firsat-o2')).dataOrNull?.id, 'firsat-o2');
    await svc.markSeen('firsat-o1');
    expect(cache.readList(LiveStoryService.seenKey), ['firsat-o1']);
    final ring = await svc.ring();
    expect(ring.map((s) => (s.id, s.seen)), [('firsat-o2', false), ('firsat-o1', true)]);
  });
}
