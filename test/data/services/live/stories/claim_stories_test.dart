import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_story_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _page(List<Object?> rows) => {
  'kayitlar': rows,
  'toplam': rows.length,
  'sayfa': 1,
  'boyut': rows.length,
};

/// `FirsatimOzeti`: varsayılan aktif, kişiye özel kodlu talep.
Map<String, Object?> _claim(
  String id, {
  String? ends,
  String durum = 'AKTIF',
  String model = 'KISIYE_OZEL_KOD',
  String? opportunity,
  String? used,
}) => {
  'talepId': id,
  'firsatId': opportunity ?? 'o-$id',
  'baslik': 'Tüm ürünlerde indirim $id',
  'indirimEtiketi': '%5',
  'isOrtagiAdi': 'FURPA',
  'logoMetni': 'FRP',
  'logoUrl': null,
  'kullanimModeli': model,
  'durum': durum,
  'kod': durum == 'AKTIF' ? 'KOD-$id' : null,
  'talepAni': '2026-12-01T09:00:00Z',
  'sonKullanmaAni': ends,
  'kullanimAni': used,
  'kodQrGosterilir': false,
};

/// Sahte canlı sunucu: yol → gövde ya da hata; tanımsız yol 404.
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
                response: Response(
                  requestOptions: o,
                  statusCode: 404,
                  data: {'title': 'yok', 'status': 404, 'kod': 'yok'},
                ),
              ),
            );
          }
          final body = route();
          if (body is int) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(
                  requestOptions: o,
                  statusCode: body,
                  data: {'title': 'hata', 'status': body, 'kod': 'hata'},
                ),
              ),
            );
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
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

  // Salı 15 Aralık 2026, 09:00 (yerel). Bitişler öğlen UTC: Türkiye'de de UTC'de de aynı gün, 09:00'dan sonra.
  final now = DateTime(2026, 12, 15, 9);

  Future<(LiveStoryService, List<RequestOptions>)> service(
    Map<String, Object? Function()> routes, {
    bool signedIn = true,
  }) async {
    final (client, cache, calls) = await _server(routes);
    return (LiveStoryService(client, cache: cache, now: () => now, signedIn: () => signedIn), calls);
  }

  bool claimsCalled(List<RequestOptions> calls) => calls.any((c) => c.path == '/firsatlarim');

  test('misafirde kodlar istenmez, halka yok', () async {
    final (svc, calls) = await service({
      'GET /firsatlarim': () => _page([_claim('t1', ends: '2026-12-16T12:00:00Z')]),
    }, signedIn: false);
    expect((await svc.ring()).map((h) => h.id), isNot(contains(LiveStoryService.claims)));
    expect(claimsCalled(calls), isFalse);
    expect((await svc.detail(LiveStoryService.claims)).errorOrNull, isA<NotFoundException>());
  });

  test('kullanılmamış, 7 gün içinde biten kodlar: en yakın biten önce, fırsat başına bir, en çok üç', () async {
    final (svc, calls) = await service({
      'GET /firsatlarim': () => _page([
        _claim('uzak', ends: '2026-12-29T12:00:00Z'), // 14 gün: pencere dışında
        _claim('hafta', ends: '2026-12-22T12:00:00Z'), // 7 gün: sınırda, girer
        _claim('iki', ends: '2026-12-17T12:00:00Z', model: 'KASADA_QR'),
        _claim('bugun', ends: '2026-12-15T12:00:00Z'),
        _claim('yarin', ends: '2026-12-16T12:00:00Z'),
        _claim('ikinci', ends: '2026-12-18T12:00:00Z', opportunity: 'o-iki'), // aynı fırsatın daha geç biten kodu
        _claim('suresiz'), // süresiz: bitmez
        _claim('kullanildi', ends: '2026-12-16T12:00:00Z', durum: 'KULLANILDI', used: '2026-12-14T10:00:00Z'),
        _claim('doldu', ends: '2026-12-14T12:00:00Z', durum: 'SURESI_DOLDU'),
        _claim('gecti', ends: '2026-12-15T05:00:00Z'), // aktif görünse de bitiş anı geçmiş
        _claim('okutuldu', ends: '2026-12-16T12:00:00Z', used: '2026-12-15T07:00:00Z'), // kullanım anı var
      ]),
    });
    final ring = await svc.ring();
    final claims = ring.singleWhere((h) => h.id == LiveStoryService.claims);
    expect((claims.kind, claims.icon, claims.segments, claims.seen), ('claim', 'qr', 3, false));
    final query = calls.firstWhere((c) => c.path == '/firsatlarim').queryParameters;
    expect(query['durum'], 'AKTIF');

    final story = ((await svc.detail(LiveStoryService.claims)) as Success<Story>).data;
    expect(story.slides.map((s) => s.id), ['kupon-bugun', 'kupon-yarin', 'kupon-iki']);
    expect(story.slides.map((s) => s.count), [0, 1, 2]);

    final today = story.slides.first;
    expect((today.tag, today.ctaLabel, today.art, today.theme), ('app.claim', 'app.showCode', 'claim', 'teal'));
    expect((today.title, today.body), ('Tüm ürünlerde indirim bugun', 'FURPA · %5 · bugün bitiyor'));
    expect((today.label, today.logo, today.stamp, today.usage), ('FURPA', 'FRP', '%5', 'code'));
    expect(today.endsAt, DateTime.parse('2026-12-15T12:00:00Z').toLocal());
    expect(today.link, const AppLink(type: 'claim', id: 'o-bugun'));
    expect(today.imageUrl, isNull, reason: 'kart çizilir, fırsat görseli değil');

    final qr = story.slides[2];
    expect((qr.usage, qr.body), ('qr', 'FURPA · %5 · son 2 gün'));
    expect(qr.link, const AppLink(type: 'claim', id: 'o-iki'));

    // Önceki tek hikâye bağlantısı gibi segment kimliği yalnız o segmenti açar.
    final one = ((await svc.detail('kupon-yarin')) as Success<Story>).data;
    expect(one.slides.single.body, 'FURPA · %5 · yarın bitiyor');
  });

  test('pencerede kod yoksa halka yok', () async {
    final (svc, calls) = await service({
      'GET /firsatlarim': () => _page([
        _claim('uzak', ends: '2026-12-23T12:00:00Z'),
        _claim('suresiz'),
        _claim('kullanildi', ends: '2026-12-16T12:00:00Z', durum: 'KULLANILDI', used: '2026-12-14T10:00:00Z'),
      ]),
    });
    expect((await svc.ring()).map((h) => h.id), isNot(contains(LiveStoryService.claims)));
    expect(claimsCalled(calls), isTrue);
    expect((await svc.detail(LiveStoryService.claims)).errorOrNull, isA<NotFoundException>());
  });

  test('liste boşsa ya da okunamazsa halka yok, diğer halkalar etkilenmez', () async {
    for (final body in <Object? Function()>[() => _page([]), () => 500, () => 401]) {
      final (svc, calls) = await service({
        'GET /firsatlarim': body,
        'GET /firsatlar': () => _page([
          {
            'id': 'o1',
            'baslik': 'Kahve indirimi',
            'kategori': 'YEMEK',
            'indirimEtiketi': '%20',
            'isOrtagi': {'ad': 'Kahve'},
          },
        ]),
      });
      final ring = await svc.ring();
      expect(ring.map((h) => h.id), [LiveStoryService.opportunities]);
      expect(claimsCalled(calls), isTrue);
    }
  });

  test('İngilizce gövde; 7. gün pencerede', () async {
    final (client, cache, _) = await _server({
      'GET /firsatlarim': () => _page([
        _claim('a', ends: '2026-12-15T12:00:00Z'),
        _claim('b', ends: '2026-12-16T12:00:00Z'),
        _claim('c', ends: '2026-12-22T12:00:00Z'), // 7 gün: sınırda, girer
      ]),
    });
    final svc = LiveStoryService(client, cache: cache, now: () => now, signedIn: () => true, language: () => 'en');
    await svc.ring();
    final story = ((await svc.detail(LiveStoryService.claims)) as Success<Story>).data;
    expect(story.slides.map((s) => s.body), [
      'FURPA · %5 · ends today',
      'FURPA · %5 · ends tomorrow',
      'FURPA · %5 · last 7 days',
    ]);
  });
}
