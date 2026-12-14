import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/catalog/catalog.dart';
import 'package:bbb_genclik_kulubu_app/data/models/map/map_pin.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_catalog_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_map_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_place_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/catalog_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/services_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Katalog uçları: tesis hizmetleri, tesis kategorileri (harita çipleri), program dersleri, eğitmen, genel takvim.

Object? fixture(String name) => jsonDecode(File('assets/live_fixtures/content/$name.json').readAsStringSync());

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
          // Rota yok → 404; rota tam sayı dönerse o kodla ret.
          final body = route == null ? 404 : route(o);
          if (body is int) {
            final res = Response<Object?>(requestOptions: o, statusCode: body, data: {'title': 'hata', 'status': body, 'kod': 'hata'});
            return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
          }
          h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: body), true);
        },
      ),
    );
    return DioClient(dio: dio, cache: cache, envelope: false);
  }

  List<RequestOptions> of(String path) => calls.where((c) => c.path == path).toList();
}

Map<String, Object?> _seans(String id, String programId, {String saat = '10:00:00', int kalan = 5}) => {
  'id': id,
  'programId': programId,
  'programAdi': 'Program $programId',
  'kategoriAdi': 'Spor',
  'renk': '#ff0000',
  'baslangicSaati': saat,
  'bitisSaati': '11:30:00',
  'cinsiyet': 'KARMA',
  'kontenjan': 10,
  'kayitliSayisi': 10 - kalan,
  'kalanKontenjan': kalan,
  'ucret': 150,
  'durum': kalan > 0 ? 'ACIK' : 'DOLU',
  'satilabilirMi': kalan > 0,
  'programKayitKodu': 'P-$programId',
  'yedekAcik': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Tesis hizmetleri', () {
    const guid = '0193b000-0000-7000-8000-000000000001';

    test('detay açıldıktan sonra GET tesisler/{GUID}/hizmetler; siteYolu → uygulama bağlantısı', () async {
      final server = _FakeServer({
        'GET /tesisler/fethiye-spor-kompleksi': (_) => fixture('tesis_detay'),
        'GET /tesisler/$guid/hizmetler': (_) => [
          {'id': 'h1', 'kategoriId': 'k1', 'ad': 'Kapalı Havuz', 'tip': 'HAVUZ', 'sporDaliAdi': 'Yüzme', 'siraNo': 1, 'siteYolu': '/programlar/p-1'},
          {'id': 'h2', 'kategoriId': 'k2', 'ad': 'Tenis', 'tip': 'KORT', 'aciklama': 'Açık kort', 'siraNo': 2, 'siteYolu': null},
        ],
      });
      final svc = LivePlaceService(await server.client());
      await svc.detail('fethiye-spor-kompleksi');
      final list = ((await svc.services('fethiye-spor-kompleksi')) as Success<List<PlaceOffering>>).data;
      expect(server.of('/tesisler/$guid/hizmetler'), hasLength(1));
      expect(list.map((s) => (s.name, s.branchName, s.description)), [('Kapalı Havuz', 'Yüzme', null), ('Tenis', null, 'Açık kort')]);
      expect((list.first.link?.type, list.first.link?.id), ('event', 'p-1'));
      expect(list.last.link, isNull);
    });

    test('GUID bilinmiyorsa istek atılmaz (boş liste); GUID ile doğrudan çağrılabilir', () async {
      final server = _FakeServer({'GET /tesisler/$guid/hizmetler': (_) => <Object?>[]});
      final svc = LivePlaceService(await server.client());
      expect(((await svc.services('bilinmeyen')) as Success).data, isEmpty);
      expect(server.calls, isEmpty);
      expect(await svc.services(guid), isA<Success<List<PlaceOffering>>>());
      expect(server.of('/tesisler/$guid/hizmetler'), hasLength(1));
    });
  });

  group('Tesis kategorileri → harita çipleri', () {
    Map<String, Object?> tesis(String slug, List<(String, String)> cats) => {
      'id': slug,
      'ad': 'Tesis $slug',
      'slug': slug,
      'enlem': 40.2,
      'boylam': 29.0,
      'kategoriler': [for (final (s, a) in cats) {'slug': s, 'ad': a}],
    };
    final tesisler = {
      'kayitlar': [
        tesis('a', [('spor', 'Spor')]),
        tesis('b', [('genclik', 'Gençlik')]),
        tesis('c', [('kafeterya', 'Kafeterya')]),
      ],
    };

    test('çip sırası ve adı panelden (siraNo); pasif ve tesissiz kategori atlanır, listede olmayan sonda', () async {
      final server = _FakeServer({
        'GET /tesisler': (_) => tesisler,
        'GET /tesis-kategorileri': (_) => [
          {'id': '1', 'ad': 'Gençlik Merkezi', 'slug': 'genclik', 'siraNo': 2, 'aktifMi': true},
          {'id': '2', 'ad': 'Spor Tesisleri', 'slug': 'spor', 'siraNo': 1, 'aktifMi': true},
          {'id': '3', 'ad': 'Kütüphane', 'slug': 'kutuphane', 'siraNo': 0, 'aktifMi': true},
          {'id': '4', 'ad': 'Eski', 'slug': 'kafeterya', 'siraNo': 0, 'aktifMi': false},
        ],
      });
      final data = ((await LiveMapService(await server.client()).pins(layer: MapLayer.places)) as Success<MapPinsData>).data;
      expect(data.categories.map((c) => (c.id, c.label)), [
        ('spor', 'Spor Tesisleri'),
        ('genclik', 'Gençlik Merkezi'),
        ('kafeterya', 'Kafeterya'),
      ]);
    });

    test('tesis-kategorileri düşerse çipler tesislerden türetilen sırada kalır', () async {
      final server = _FakeServer({'GET /tesisler': (_) => tesisler});
      final data = ((await LiveMapService(await server.client()).pins(layer: MapLayer.places)) as Success<MapPinsData>).data;
      expect(data.categories.map((c) => c.label), ['Spor', 'Gençlik', 'Kafeterya']);
      expect(server.of('/tesis-kategorileri'), hasLength(1));
    });
  });

  group('Program dersleri ve eğitmen', () {
    test('GET programlar/{id}/dersler → başlangıca göre sıralı; durum eşlenir, tarihsiz ders atılır', () async {
      final server = _FakeServer({
        'GET /programlar/p1/dersler': (_) => [
          {'id': 'd2', 'programId': 'p1', 'tarih': '2026-12-20', 'baslangicSaati': '10:00:00', 'bitisSaati': '11:00:00', 'durum': 'IPTAL'},
          {'id': 'd1', 'programId': 'p1', 'tarih': '2026-12-13', 'baslangicSaati': '09:30:00', 'bitisSaati': '10:30:00', 'egitmenId': 'e1', 'durum': 'PLANLI', 'notlar': 'Salon B'},
          {'id': 'bozuk', 'programId': 'p1', 'tarih': null, 'baslangicSaati': '10:00:00'},
        ],
      });
      final list = ((await LiveCatalogService(await server.client()).lessons('p1')) as Success<List<ProgramLesson>>).data;
      expect(list.map((l) => (l.id, l.status, l.trainerId, l.note)), [
        ('d1', LessonStatus.planned, 'e1', 'Salon B'),
        ('d2', LessonStatus.cancelled, null, null),
      ]);
      expect(list.first.startsAt, DateTime(2026, 12, 13, 9, 30));
      expect(list.first.endsAt, DateTime(2026, 12, 13, 10, 30));
    });

    test('GET egitmenler/{id} → profil (göreli avatar site adresine); pasif eğitmen 404 → NotFound', () async {
      final server = _FakeServer({
        'GET /egitmenler/e1': (_) => {
          'id': 'e1',
          'unvan': 'Yüzme Antrenörü',
          'biyografi': '10 yıllık deneyim',
          'avatarUrl': '/api/v1/medya/m1/icerik',
          'uzmanlik': 'Çocuk yüzme',
          'ortPuan': 4.6,
        },
      });
      final svc = LiveCatalogService(await server.client());
      final t = ((await svc.trainer('e1')) as Success<TrainerProfile>).data;
      expect((t.title, t.bio, t.expertise, t.rating), ('Yüzme Antrenörü', '10 yıllık deneyim', 'Çocuk yüzme', 4.6));
      expect(t.avatarUrl, '${ApiConfig.liveSiteUrl}/api/v1/medya/m1/icerik');
      expect(((await svc.trainer('pasif')) as Failure).error, isA<NotFoundException>());
    });
  });

  group('Genel takvim', () {
    test('GET takvim?tarih + tip=ETKINLIK → günler sıralı, etkinlik programları işaretli, özel gün', () async {
      final server = _FakeServer({
        'GET /takvim': (o) => o.queryParameters['tip'] == 'ETKINLIK'
            ? [
                {'tarih': '2026-12-12', 'gun': 'Cumartesi', 'seanslar': [_seans('s2', 'etk-1')]},
              ]
            : [
                {
                  'tarih': '2026-12-12',
                  'gun': 'Cumartesi',
                  'seanslar': [_seans('s2', 'etk-1', saat: '14:00:00'), _seans('s1', 'kurs-1', saat: '09:00:00', kalan: 0)],
                },
                {'tarih': '2026-12-11', 'gun': 'Cuma', 'ozelGunTipi': 'RESMI_TATIL', 'ozelGunAciklamasi': 'Bayram', 'seanslar': <Object?>[]},
              ],
      });
      final days = ((await LiveCatalogService(await server.client()).calendar(date: DateTime(2026, 12, 11))) as Success<List<CalendarDay>>).data;
      expect(server.of('/takvim').map((c) => c.queryParameters['tarih']).toSet(), {'2026-12-11'});
      expect(server.of('/takvim').map((c) => c.queryParameters['tip']).toSet(), {null, 'ETKINLIK'});
      expect(days.map((d) => d.date), [DateTime(2026, 12, 11), DateTime(2026, 12, 12)]);
      expect(days.first.specialDayNote, 'Bayram');
      final sessions = days.last.sessions;
      expect(sessions.map((s) => (s.programId, s.isEvent, s.remaining, s.sellable, s.status)), [
        ('kurs-1', false, 0, false, 'DOLU'),
        ('etk-1', true, 5, true, 'ACIK'),
      ]);
      expect(sessions.last.startsAt, DateTime(2026, 12, 12, 14));
      expect(sessions.last.price, 150);
      expect(sessions.last.tone, startsWith('tile'));
    });

    test('etkinlik isteği düşerse seanslar seans ekranına gider; ana istek düşerse hata', () async {
      final server = _FakeServer({
        'GET /takvim': (o) {
          if (o.queryParameters['tip'] != null) return 500;
          return [
            {'tarih': '2026-12-12', 'seanslar': [_seans('s2', 'etk-1')]},
          ];
        },
      });
      final days = ((await LiveCatalogService(await server.client()).calendar(date: DateTime(2026, 12, 12))) as Success<List<CalendarDay>>).data;
      expect(days.single.sessions.single.isEvent, isFalse);

      final down = await LiveCatalogService(await _FakeServer({}).client()).calendar(date: DateTime(2026, 12, 12));
      expect(down, isA<Failure<List<CalendarDay>>>());
    });
  });

  test('CatalogMappers.orderChips: panel listesi boşsa çipler değişmez', () {
    const chips = [MapCategory(id: 'b', label: 'B'), MapCategory(id: 'a', label: 'A')];
    expect(CatalogMappers.orderChips(chips, const []), chips);
    expect(CatalogMappers.orderChips(chips, const [('a', 'Alfa')]).map((c) => c.label), ['Alfa', 'B']);
  });

  test('SportsMappers.catalog + yas-gruplari: programın kendi grubu, yoksa yaş aralığı örtüşen gruplar; boşsa kategoriler', () {
    Map<String, dynamic> program(String id, {List<String> gruplar = const [], int? min, int? maks}) => {
      'id': id,
      'sporDaliSlug': 'yuzme',
      'donemAdi': 'Güz',
      'kategoriAdi': 'Çocuk',
      'kalanKontenjan': 3,
      'yasGruplari': [for (final g in gruplar) {'id': g}],
      'minYas': min,
      'maksYas': maks,
    };
    final yasGruplari = [
      {'id': 'g1', 'ad': '7–10 yaş', 'minYas': 7, 'maksYas': 10},
      {'id': 'g2', 'ad': '11–14 yaş', 'minYas': 11, 'maksYas': 14},
    ];
    final catalog = SportsMappers.catalog(
      sporDallari: [
        {'id': 'b1', 'ad': 'Yüzme', 'slug': 'yuzme'},
      ],
      donemler: [
        {'id': 't1', 'ad': 'Güz'},
      ],
      kategoriler: const [],
      programlar: [program('kendi', gruplar: ['g2']), program('aralik', min: 9, maks: 12), program('disarida', min: 16, maks: 18)],
      yasGruplari: yasGruplari,
    );
    expect(catalog.ageGroups.map((a) => (a.id, a.label)), [('g1', '7–10 yaş'), ('g2', '11–14 yaş')]);
    expect(catalog.branches.single.offers.map((o) => (o.itemId, o.ageGroupId, o.termId)), [
      ('kendi', 'g2', 't1'),
      ('aralik', 'g1', 't1'),
      ('aralik', 'g2', 't1'),
    ]);
  });
}
