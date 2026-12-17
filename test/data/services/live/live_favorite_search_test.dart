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

  group('LiveSearchService genel arama (GET arama)', () {
    Map<String, Object?> yanit() => {
          'sorgu': 'yüzme',
          'toplam': 9,
          'gruplar': [
            {
              'kategori': 'havuz',
              'toplam': 6,
              'sonuclar': [
                {'baslik': 'Yüzme Kursu', 'ozet': 'Mihraplı', 'yol': '/havuzlar/mihrapli/0b9f4a8e-2c1d-4e5f-9a7b-1c2d3e4f5a6b', 'gorsel': '/api/v1/medya/m1/icerik'},
                {'baslik': 'Güvensiz', 'yol': 'javascript:alert(1)'},
              ],
            },
            {
              'kategori': 'haber',
              'toplam': 2,
              'sonuclar': [
                {'baslik': 'Havuz açıldı', 'yol': '/haberler/havuz-acildi', 'tarih': '2026-12-01T09:00:00Z'},
              ],
            },
            {'kategori': 'bilinmeyen', 'toplam': 1, 'sonuclar': [{'baslik': 'x', 'yol': '/x'}]},
            {'kategori': 'sss', 'toplam': 1, 'sonuclar': [{'baslik': 'Nasıl kayıt olurum?', 'yol': '/sss#soru-42'}]},
          ],
        };

    test('gruplar sunucunun sırasıyla; bilinmeyen kategori ve güvensiz yol düşer; yol → uygulama hedefi', () async {
      final server = _FakeServer({'GET /arama': (_) => yanit()});
      final r = (await LiveSearchService(await server.client()).grouped('yüzme')).dataOrNull!;
      expect(r.groups.map((g) => g.category), ['havuz', 'haber', 'sss']);
      expect(r.groups.first.total, 6, reason: 'rozet grup toplamı');
      final kurs = r.groups.first.items.single;
      expect(kurs.type, SearchResultType.program);
      expect(kurs.link?.type, 'sessions');
      expect(kurs.link?.id, '0b9f4a8e-2c1d-4e5f-9a7b-1c2d3e4f5a6b');
      expect(kurs.imageUrl, endsWith('/api/v1/medya/m1/icerik'));
      final haber = r.groups[1].items.single;
      expect((haber.type, haber.link?.type, haber.link?.id), (SearchResultType.news, 'content', 'havuz-acildi'));
      expect(haber.subtitle, isNotEmpty, reason: 'özet yoksa tarih');
      expect(r.groups[2].items.single.link?.type, 'faq');
      expect(r.groups[2].items.single.link?.id, '42');
      final q = server.of('GET', '/arama').single.queryParameters;
      expect(q, {'q': 'yüzme'}, reason: 'kategorisiz özet: limit/atla/niyet yok');
    });

    test('sekme: kategori + limit + atla; niyet=SAYFA yalnız istenince', () async {
      final server = _FakeServer({'GET /arama': (_) => yanit()});
      final s = LiveSearchService(await server.client());
      await s.grouped('yüzme', category: 'havuz', offset: 12, countAsPage: true);
      await s.grouped('yüzme', category: 'havuz', offset: 999);
      final calls = server.of('GET', '/arama');
      expect(calls[0].queryParameters, {'q': 'yüzme', 'kategori': 'havuz', 'limit': 12, 'atla': 12, 'niyet': 'SAYFA'});
      expect(calls[1].queryParameters['atla'], 480, reason: 'sunucu sınırı');
    });

    test('düz liste sözleşmesi tür süzgeciyle', () async {
      final server = _FakeServer({'GET /arama': (_) => yanit()});
      final r = (await LiveSearchService(await server.client()).search('yüzme', types: ['news'])).dataOrNull!;
      expect(r.map((e) => e.title), ['Havuz açıldı']);
    });

    test('tıklama: yalnız sorgu + grup kodu (+ niyet); hata yutulur', () async {
      final server = _FakeServer({'POST /arama/tiklama': (_) => null});
      final s = LiveSearchService(await server.client());
      await s.reportClick(query: ' yüzme ', category: 'havuz', countAsPage: true);
      await s.reportClick(query: 'yüzme', category: 'bilinmeyen');
      expect(server.of('POST', '/arama/tiklama').single.data, {'sorgu': 'yüzme', 'kategori': 'havuz', 'niyet': 'SAYFA'});
      await LiveSearchService(await _FakeServer({}).client()).reportClick(query: 'yüzme', category: 'havuz');
    });

    test('programIdForSlug: GUID olduğu gibi, slug programlar/slug ucundan', () async {
      final server = _FakeServer({
        // Canlı yanıt: `{guncelSlug, redirectMi, detay}`; düz detay dönen eski sunucu da okunur.
        'GET /programlar/slug/3-acik-kort-kiralama': (_) => {
          'guncelSlug': '3-acik-kort-kiralama',
          'redirectMi': false,
          'detay': {'id': 'k-guid', 'ad': '3. Açık Kort Kiralama'},
        },
        'GET /programlar/slug/yuzme-kursu': (_) => {'id': 'p-guid', 'ad': 'Yüzme'},
      });
      final s = LiveSearchService(await server.client());
      expect((await s.programIdForSlug('3-acik-kort-kiralama')).dataOrNull, 'k-guid');
      expect((await s.programIdForSlug('yuzme-kursu')).dataOrNull, 'p-guid');
      expect((await s.programIdForSlug('0b9f4a8e-2c1d-4e5f-9a7b-1c2d3e4f5a6b')).dataOrNull, '0b9f4a8e-2c1d-4e5f-9a7b-1c2d3e4f5a6b');
      // Bilinmeyen ad: "bulunamadı" (bağlantı hatası değil).
      expect((await s.programIdForSlug('yok')).errorOrNull, isA<NotFoundException>());
    });
  });

  group('LiveSearchService sık arananlar (GET arama/populer)', () {
    test('sorgular listelenir (kısa ve tekrar düşer); uç hata verirse liste boş', () async {
      final server = _FakeServer({
        'GET /arama/populer': (_) => {'dil': 'tr', 'sorgular': ['Yüzme', 'Tenis', 'Yüzme', 'a']},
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
