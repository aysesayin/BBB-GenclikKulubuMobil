import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_result.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_place_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_search_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı: tesis favorisi (`favorilerim` / `favori`), fırsat araması (`firsatlar`), paylaşım bağlantısı.
void main() {
  const guid = '01a216ae-aaaa-7000-8000-000000000001';
  Map<String, dynamic> tesis() => {'id': guid, 'ad': 'Fethiye Spor Kompleksi', 'slug': 'fethiye', 'hizmetler': <Object>[]};

  group('LivePlaceService favori', () {
    test('girişliyken detay favorilerim\'den işaretlenir; toggle POST favori {TESIS, guid}', () async {
      final server = _FakeServer({
        'GET /tesisler/fethiye': (_) => tesis(),
        'GET /favorilerim': (_) => [
              {'id': 'f1', 'hedefTipi': 'TESIS', 'hedefId': guid, 'hedefAdi': 'Fethiye'},
            ],
        'POST /favori': (_) => {'basarili': true, 'favoride': false},
      });
      final svc = LivePlaceService(await server.client(), isAuthenticated: () => true);
      final d = (await svc.detail('fethiye')).dataOrNull!;
      expect(d.favorite, isTrue);
      expect(server.of('GET', '/favorilerim').single.queryParameters['hedefTipi'], 'TESIS');

      final r = await svc.toggleFavorite('fethiye', current: true);
      expect(r.dataOrNull, isFalse);
      expect(server.of('POST', '/favori').single.data, {'hedefTipi': 'TESIS', 'hedefId': guid});
    });

    test('misafir: favorilerim sorulmaz (401 / oturum yenileme tetiklenmez)', () async {
      final server = _FakeServer({'GET /tesisler/fethiye': (_) => tesis()});
      final d = (await LivePlaceService(await server.client()).detail('fethiye')).dataOrNull!;
      expect(d.favorite, isFalse);
      expect(server.of('GET', '/favorilerim'), isEmpty);
    });

    test('sunucu reddederse ConflictException (mesaj + kod taşınır)', () async {
      final server = _FakeServer({
        'GET /tesisler/fethiye': (_) => tesis(),
        'POST /favori': (_) => {'basarili': false, 'hataKodu': 'favori.hedef_yok', 'mesaj': 'Tesis bulunamadı'},
      });
      final svc = LivePlaceService(await server.client(), isAuthenticated: () => true);
      await svc.detail('fethiye');
      final error = (await svc.toggleFavorite('fethiye', current: false)).errorOrNull;
      expect(error, isA<ConflictException>());
      expect(error?.code, 'favori.hedef_yok');
      expect(error?.serverMessage, 'Tesis bulunamadı');
    });

    test('detay yüklenmeden toggle → NotFoundException (GUID bilinmiyor)', () async {
      final svc = LivePlaceService(await _FakeServer({}).client(), isAuthenticated: () => true);
      expect((await svc.toggleFavorite('bilinmeyen', current: false)).errorOrNull, isA<NotFoundException>());
    });
  });

  group('LiveSearchService fırsatlar', () {
    test('firsatlar {kayitlar} → başlık / iş ortağı süzgeci, tür opportunity', () async {
      final server = _FakeServer({
        'GET /programlar': (_) => {'kayitlar': <Object>[], 'sayfa': 1, 'boyut': 50, 'toplamKayit': 0},
        'GET /tesisler': (_) => {'kayitlar': <Object>[], 'sayfa': 1, 'boyut': 50, 'toplamKayit': 0},
        'GET /firsatlar': (_) => {
              'kayitlar': [
                {'id': 'o1', 'baslik': 'Kahve %20 indirim', 'isOrtagi': {'ad': 'Kafe Gençlik'}, 'indirimEtiketi': '%20'},
                {'id': 'o2', 'baslik': 'Sinema bileti', 'isOrtagi': {'ad': 'Kent Sineması'}, 'indirimEtiketi': '1+1'},
              ],
              'sayfa': 1,
              'boyut': 50,
              'toplamKayit': 2,
            },
      });
      final r = (await LiveSearchService(await server.client()).search('kafe')).dataOrNull!;
      expect(r.map((x) => x.id), ['o1']);
      expect(r.single.type, SearchResultType.opportunity);
      expect(r.single.subtitle, 'Kafe Gençlik · %20');
    });

    test('Türkçe büyük harfle de bulunur; yalnız fırsat istenirse yalnız firsatlar sorulur', () async {
      final server = _FakeServer({
        'GET /firsatlar': (_) => {
              'kayitlar': [
                {'id': 'o3', 'baslik': 'Kitap indirimi', 'isOrtagi': {'ad': 'Kitapçı'}, 'indirimEtiketi': '%15'},
              ],
              'sayfa': 1,
              'boyut': 50,
              'toplamKayit': 1,
            },
      });
      final r = (await LiveSearchService(await server.client()).search('KİTAP', types: ['opportunity'])).dataOrNull!;
      expect(r.single.title, 'Kitap indirimi');
      expect(r.single.subtitle, 'Kitapçı · %15');
      expect(server.calls.map((c) => c.path), ['/firsatlar']);
    });

    test('uç yayında değilse (404) fırsat sonucu boş, arama bozulmaz', () async {
      final server = _FakeServer({
        'GET /programlar': (_) => {'kayitlar': <Object>[], 'sayfa': 1, 'boyut': 50, 'toplamKayit': 0},
        'GET /tesisler': (_) => {'kayitlar': <Object>[], 'sayfa': 1, 'boyut': 50, 'toplamKayit': 0},
      });
      final r = await LiveSearchService(await server.client()).search('x');
      expect(r, isA<Success<List<SearchResult>>>());
      expect(r.dataOrNull, isEmpty);
      expect(server.of('GET', '/firsatlar'), hasLength(1));
    });
  });

  group('LiveSearchService popüler etiketler', () {
    test('aktif spor dalları etiket olur; uç hata verirse liste boş', () async {
      final server = _FakeServer({
        'GET /spor-dallari': (_) => [
              {'id': 'd1', 'ad': 'Yüzme', 'slug': 'yuzme', 'aktifMi': true},
              {'id': 'd2', 'ad': 'Eskrim', 'slug': 'eskrim', 'aktifMi': false},
              {'id': 'd3', 'ad': 'Tenis', 'slug': 'tenis', 'aktifMi': true},
            ],
      });
      expect((await LiveSearchService(await server.client()).popular()).dataOrNull, ['Yüzme', 'Tenis']);
      final r = await LiveSearchService(await _FakeServer({}).client()).popular();
      expect(r, isA<Success<List<String>>>());
      expect(r.dataOrNull, isEmpty);
    });
  });

  group('paylaşım bağlantısı', () {
    late ApiBackend backend;
    setUp(() => backend = ApiConfig.backend);
    tearDown(() => ApiConfig.backend = backend);

    test('canlı: sitenin herkese açık etkinlik listesi (yer tutucu alan adı yok)', () {
      ApiConfig.backend = ApiBackend.live;
      expect(ApiEndpoints.eventShareLink('e1'), 'https://genclik.bursa.bel.tr/etkinlikler');
      expect(ApiEndpoints.eventShareLink('e1'), isNot(contains('ORNEK')));
    });

    test('mock: uygulama deep link\'i', () {
      ApiConfig.backend = ApiBackend.mock;
      expect(ApiEndpoints.eventShareLink('e1'), endsWith('/etkinlik/e1'));
    });
  });
}

/// Yol → yanıt eşlemeli sahte canlı sunucu (zarfsız). Eşleşme yoksa 404 ProblemDetails.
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
          final handler = routes['${o.method} ${o.path}'];
          if (handler == null) {
            return h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404, 'kod': 'yok'}),
                type: DioExceptionType.badResponse,
              ),
              true,
            );
          }
          h.resolve(Response(requestOptions: o, statusCode: 200, data: handler(o)));
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<RequestOptions> of(String method, String path) => calls.where((c) => c.method == method && c.path == path).toList();
}
