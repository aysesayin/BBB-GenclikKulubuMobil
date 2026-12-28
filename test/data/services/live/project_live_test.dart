import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_project_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/project_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canlı `GET projeler` (18 Ara 2026) örneği; sayılar int32 olduğu için metin de gelebilir.
Map<String, dynamic> _summary({String slug = 'yuzme-bilmeyen-kalmasin', bool menu = true, Object programs = 16}) => {
  'id': '01a27e72-a0ae-7e0d-aa70-ef5e8ba81ebf',
  'ad': 'Yüzme Bilmeyen Kalmasın',
  'slug': slug,
  'kisaAciklama': null,
  'ikon': 'swim',
  'kapakMedyaId': null,
  'menudeGoster': menu,
  'programSayisi': programs,
  'tesisSayisi': '4',
};

final _detail = <String, dynamic>{
  'id': '01a27e72-a0ae-7e0d-aa70-ef5e8ba81ebf',
  'ad': 'Yüzme Bilmeyen Kalmasın',
  'slug': 'yuzme-bilmeyen-kalmasin',
  'kisaAciklama': null,
  'ikon': 'swim',
  'kapakMedyaId': 'medya-1',
  'tanitim': '  ',
  'baslangicTarihi': '2026-12-01',
  'bitisTarihi': null,
  'programSayisi': 16,
  'tesisler': [
    {'id': 't-fethiye', 'ad': 'Fethiye Spor Tesisleri', 'slug': 'fethiye-spor-kulubu', 'programSayisi': 4},
    {'id': 't-gursu', 'ad': 'Gürsu Yüzme Havuzu', 'slug': 'gursu-yuzme-havuzu', 'programSayisi': '4'},
  ],
};

Map<String, dynamic> _program(String id, {String tesis = 't-gursu', String tesisAdi = 'Gürsu Yüzme Havuzu', num ucret = 0, String model = 'DAVETLI'}) => {
  'id': id,
  'ad': '$tesisAdi – Yüzme Bilmeyen Kalmasın – 5. Dönem',
  'kategoriAdi': 'Yüzme Bilmeyen Kalmasın',
  'donemAdi': '2026-2027 Yetişkin Kış Sezonu 5. Dönem',
  'ustDonemAdi': '2026-2027 Yetişkin Kış Sezonu',
  'tesisAdi': tesisAdi,
  'tesisId': tesis,
  'ucretliMi': ucret > 0,
  'ucret': ucret,
  'kontenjan': 20,
  'kalanKontenjan': 20,
  'kayitAlinabilirMi': false,
  'kategoriKodu': 'YUZME_BILMEYEN_KALMASIN',
  'sporDaliSlug': 'yuzme',
  'kayitModeli': model,
  'minYas': 6,
  'maksYas': null,
  'kayitDurumu': {'kod': model, 'satisBaslangici': '2026-11-25T21:00:00Z', 'satisKapanis': '2027-01-24T21:00:00Z'},
  'projeSlug': 'yuzme-bilmeyen-kalmasin',
};

Map<String, dynamic> _page(List<Map<String, dynamic>> rows, {int page = 1, int pages = 1}) => {
  'kayitlar': rows,
  'sayfa': page,
  'boyut': 100,
  'toplamKayit': rows.length,
  'toplamSayfa': pages,
};

/// Sahte canlı sunucu: `METHOD yol` → gövde; eşleşmeyen istek 404.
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ProjectMappers', () {
    test('ProjeOzetDto: metin sayılar, boş açıklama, menü bayrağı; adressiz proje atılır', () {
      final list = ProjectMappers.summaries([_summary(programs: '16'), _summary(slug: ''), _summary(slug: 'b', menu: false)]);
      expect(list, hasLength(2));
      final p = list.first;
      expect(p.name, 'Yüzme Bilmeyen Kalmasın');
      expect(p.icon, 'swim');
      expect(p.summary, '');
      expect(p.coverUrl, isNull);
      expect(p.programCount, 16);
      expect(p.facilityCount, 4);
      expect(p.showInMenu, isTrue);
      expect(list.last.showInMenu, isFalse);
    });

    test('ProjeDetayDto: tesisler, tarih, kapak 800 px, boş tanıtım', () {
      final d = ProjectMappers.detail(_detail);
      expect(d.startDate, DateTime(2026, 12));
      expect(d.endDate, isNull);
      expect(d.intro, '');
      expect(d.coverUrl, endsWith('/medya/medya-1/icerik?boy=800'));
      expect(d.facilities.map((f) => (f.name, f.programCount)), [('Fethiye Spor Tesisleri', 4), ('Gürsu Yüzme Havuzu', 4)]);
    });

    test('program: tesis adı ve dönem; DAVETLI antrenör seçer, ücretsiz', () {
      final p = ProjectMappers.program(_program('p1'));
      expect(p.facilityId, 't-gursu');
      expect(p.facilityName, 'Gürsu Yüzme Havuzu');
      expect(p.termName, '2026-2027 Yetişkin Kış Sezonu 5. Dönem');
      expect(p.item.invited, isTrue);
      expect(p.item.registration?.code, RegistrationCode.invited);
      expect(p.item.isFree, isTrue);
      expect(p.item.minAge, 6);
    });

    test('highlight: tesis sayısı ayrı tesislerden, ücretli program varsa ücretsiz değil; program yoksa null', () {
      final project = ProjectMappers.summary(_summary());
      final h = ProjectMappers.highlight(project, [
        _program('a'),
        _program('b'),
        _program('c', tesis: 't-kestel', tesisAdi: 'Kestel Yüzme Havuzu', ucret: 250),
      ])!;
      expect((h.programCount, h.facilityCount, h.free), (3, 2, false));
      expect(ProjectMappers.highlight(project, const []), isNull);
    });
  });

  group('LiveProjectService', () {
    test('page: üst bilgi + projeSlug ile bütün program sayfaları', () async {
      final server = _FakeServer({
        'GET /projeler/yuzme-bilmeyen-kalmasin': (_) => _detail,
        'GET /programlar': (o) => switch (o.queryParameters['sayfa']) {
          1 => _page([_program('p1'), _program('p2')], pages: 2),
          _ => _page([_program('p3', tesis: 't-fethiye', tesisAdi: 'Fethiye Spor Tesisleri')], page: 2, pages: 2),
        },
      });
      final r = await LiveProjectService(await server.client()).page('yuzme-bilmeyen-kalmasin');
      final page = (r as Success).data;
      expect(page.project.name, 'Yüzme Bilmeyen Kalmasın');
      expect(page.programs.map((p) => p.item.id), ['p1', 'p2', 'p3']);
      final programCalls = server.calls.where((c) => c.path == '/programlar').toList();
      expect(programCalls.map((c) => c.queryParameters['projeSlug']).toSet(), {'yuzme-bilmeyen-kalmasin'});
      expect(programCalls.map((c) => c.queryParameters['sayfa']), [1, 2]);
    });

    test('page: proje yoksa (404) NotFoundException', () async {
      final server = _FakeServer({'GET /programlar': (_) => _page(const [])});
      final r = await LiveProjectService(await server.client()).page('bitmis-proje');
      expect(r.errorOrNull, isA<NotFoundException>());
    });

    test('page: programlar okunamazsa sayfa programsız açılır', () async {
      final server = _FakeServer({'GET /projeler/yuzme-bilmeyen-kalmasin': (_) => _detail});
      final r = await LiveProjectService(await server.client()).page('yuzme-bilmeyen-kalmasin');
      expect((r as Success).data.programs, isEmpty);
    });

    test('highlights: branştaki programı olan projeler; programsız proje atlanır', () async {
      final server = _FakeServer({
        'GET /projeler': (_) => [_summary(), _summary(slug: 'tenis-projesi')],
        'GET /programlar': (o) => o.queryParameters['projeSlug'] == 'yuzme-bilmeyen-kalmasin'
            ? _page([_program('a'), _program('b', tesis: 't-fethiye')])
            : _page(const []),
      });
      final r = await LiveProjectService(await server.client()).highlights(branch: 'yuzme');
      final list = (r as Success).data;
      expect(list, hasLength(1));
      expect((list.first.project.slug, list.first.programCount, list.first.facilityCount, list.first.free), ('yuzme-bilmeyen-kalmasin', 2, 2, true));
      expect(server.calls.where((c) => c.path == '/programlar').map((c) => c.queryParameters['sporDali']).toSet(), {'yuzme'});
    });
  });
}
