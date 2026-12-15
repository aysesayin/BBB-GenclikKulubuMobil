import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_story_service.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _busk = 'Acemler BUSKİ Spor Tesisleri';
const _pool = 'Fethiye Yüzme Havuzu';

/// `KayitDto` (bkz. assets/live_fixtures/services/kayitlarim.json): varsayılan onaylı, ödenmiş, Salı ve Perşembe
/// 17:00–18:00 cimnastik dersi.
Map<String, Object?> _kayit(
  String id, {
  String durum = 'ONAYLANDI',
  String odeme = 'ODENDI',
  List<int> days = const [2, 4],
  String from = '2026-10-05',
  String to = '2026-12-31',
  String start = '17:00:00',
  String end = '18:00:00',
  String program = 'p1',
  String name = '$_busk – Cimnastik Spor Okulu – 5. Dönem',
  String place = _busk,
  String category = 'Cimnastik Spor Okulu',
  String type = 'KURS',
  String? child,
  String? trial,
  bool escort = false,
}) => {
  'id': id,
  'programId': program,
  'programAdi': name,
  'tesisAdi': place,
  'katilimciTipi': child == null ? 'KENDISI' : 'COCUGU',
  'cocukId': child,
  'durum': durum,
  'odemeDurumu': odeme,
  'beklemeSirasi': null,
  'baslangicTarihi': from,
  'bitisTarihi': to,
  'baslangicSaati': start,
  'bitisSaati': end,
  'dersGunleri': days,
  'kayitTarihi': '2026-10-01T09:00:00Z',
  'grupId': null,
  'grupAdi': null,
  'kategoriAdi': category,
  'kategoriTipi': type,
  'denemeBitis': trial,
  'veliKaydiMi': escort,
};

/// Sahte canlı sunucu: yol → gövde; tanımsız yol 404 (diğer halkaların kaynakları boş kalır).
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
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });
  setUp(() {
    backend = ApiConfig.backend;
    ApiConfig.backend = ApiBackend.live;
  });
  tearDown(() => ApiConfig.backend = backend);

  // 15 Aralık 2026 Salı.
  final tuesday = DateTime(2026, 12, 15);

  Future<(LiveStoryService, List<RequestOptions>)> service(
    Map<String, Object? Function()> routes, {
    required DateTime now,
    bool signedIn = true,
    String lang = 'tr',
  }) async {
    final (client, cache, calls) = await _server(routes);
    final svc = LiveStoryService(client, cache: cache, now: () => now, signedIn: () => signedIn, language: () => lang);
    return (svc, calls);
  }

  HomeStory? lessonRing(List<HomeStory> ring) => ring.where((h) => h.id == LiveStoryService.lesson).firstOrNull;

  Future<List<StorySlide>> slides(LiveStoryService svc) async =>
      ((await svc.detail(LiveStoryService.lesson)) as Success<Story>).data.slides;

  test('misafirde kayıtlar istenmez, halka yok', () async {
    final (svc, calls) = await service(
      {
        'GET /kayitlarim': () => [_kayit('a')],
      },
      now: tuesday.add(const Duration(hours: 14)),
      signedIn: false,
    );
    expect(lessonRing(await svc.ring()), isNull);
    expect(calls.map((c) => c.path), isNot(contains('/kayitlarim')));
    expect(calls.map((c) => c.path), isNot(contains('/profil/cocuklar')));
  });

  test('bugün dersler: en yakın önce; iptal, bekleme, ödeme bekleyen, etkinlik, dönem dışı ve veli kaydı atlanır', () async {
    final (svc, calls) = await service({
      'GET /kayitlarim': () => {
        'kayitlar': [
          _kayit(
            'cocuk',
            program: 'p2',
            name: 'Yüzme Kursu 6-9 Yaş',
            place: _pool,
            category: 'Yüzme Kursu',
            days: [2],
            start: '19:00:00',
            end: '20:00:00',
            child: 'c1',
          ),
          _kayit(
            'veli',
            program: 'p2',
            name: 'Yüzme Kursu 6-9 Yaş',
            place: _pool,
            days: [2],
            start: '19:00:00',
            end: '20:00:00',
            escort: true,
          ),
          _kayit('yarin', program: 'p3', days: [3], start: '10:00:00'),
          _kayit('iptal', durum: 'VATANDAS_IPTAL', odeme: 'IADE_EDILDI', days: [2], start: '15:00:00'),
          _kayit('bekleme', durum: 'BEKLEME_LISTESI', odeme: 'YOK', days: [2], start: '15:30:00'),
          _kayit('odeme', durum: 'BEKLEMEDE', odeme: 'BEKLEMEDE', days: [2], start: '16:00:00'),
          _kayit('etkinlik', type: 'ETKINLIK', days: [2], start: '16:30:00'),
          _kayit('bitti', to: '2026-12-01', days: [2], start: '15:00:00'),
          _kayit('baslamadi', from: '2026-12-16', days: [2], start: '15:00:00'),
          _kayit('gecti', program: 'p4', days: [2], start: '12:00:00'),
          _kayit('a'),
        ],
      },
      'GET /programlar/p1': () => {'id': 'p1', 'sporDaliSlug': 'cimnastik'},
      'GET /programlar/p2': () => {'id': 'p2', 'sporDaliSlug': 'yuzme'},
      'GET /profil/cocuklar': () => [
        {'id': 'c1', 'ad': 'Ayşe', 'soyad': 'Yılmaz', 'yas': 8},
      ],
    }, now: tuesday.add(const Duration(hours: 14)));
    final ring = lessonRing(await svc.ring());
    expect((ring?.kind, ring?.icon, ring?.segments, ring?.seen), ('lesson', 'clock', 2, false));

    final lessons = await slides(svc);
    expect(lessons.map((s) => s.id), ['ders-a-2026-12-15', 'ders-cocuk-2026-12-15']);
    final first = lessons.first;
    expect((first.tag, first.ctaLabel, first.theme, first.art), ('app.lesson', 'app.openLesson', 'fresh', 'lesson'));
    expect(first.title, 'Cimnastik Spor Okulu – 5. Dönem', reason: 'tesis adı başlıkta tekrarlanmaz');
    expect(first.body, 'Bugün 17:00 · $_busk');
    expect((first.label, first.motif, first.place), ('Cimnastik Spor Okulu', 'cimnastik', _busk));
    expect((first.startsAt, first.endsAt), (DateTime(2026, 12, 15, 17), DateTime(2026, 12, 15, 18)));
    expect(first.weekdays, [2, 4]);
    expect(routeForLink(first.link!), Routes.applications);

    final kid = lessons.last;
    expect(kid.body, 'Ayşe · Bugün 19:00 · $_pool');
    expect((kid.title, kid.motif, kid.label), ('Yüzme Kursu 6-9 Yaş', 'yuzme', 'Yüzme Kursu'));

    // Yalnız gösterilen derslerin programı istenir.
    final paths = calls.map((c) => c.path).toList();
    expect(paths, containsAll(['/kayitlarim', '/programlar/p1', '/programlar/p2', '/profil/cocuklar']));
    expect(paths, isNot(contains('/programlar/p3')));
    expect(paths, isNot(contains('/programlar/p4')));
  });

  test('bugün ders kalmadıysa yalnız en yakın ders: yarın ya da haftanın günü; dal okunamazsa motif boş', () async {
    final evening = tuesday.add(const Duration(hours: 20));
    // Perşembe 17:00 ve Çarşamba 10:00 → yalnız yarınki.
    var (svc, calls) = await service({
      'GET /kayitlarim': () => [
        _kayit('a'),
        _kayit('yarin', program: 'p3', days: [3], start: '10:00:00', end: '11:30:00'),
      ],
    }, now: evening);
    var lessons = await slides(svc);
    expect(lessons.map((s) => s.id), ['ders-yarin-2026-12-16']);
    expect(lessons.single.body, 'Yarın 10:00 · $_busk');
    expect(lessons.single.endsAt, DateTime(2026, 12, 16, 11, 30));
    expect(lessons.single.motif, '', reason: 'program ayrıntısı 404');
    expect(calls.map((c) => c.path), isNot(contains('/profil/cocuklar')), reason: 'çocuk kaydı yok');

    // Yalnız Salı–Perşembe dersi → Perşembe, haftanın günüyle.
    (svc, calls) = await service({
      'GET /kayitlarim': () => [_kayit('a')],
    }, now: evening);
    lessons = await slides(svc);
    expect(lessons.single.startsAt, DateTime(2026, 12, 17, 17));
    expect(lessons.single.body, '${Fmt.weekdayShort(DateTime(2026, 12, 17), 'tr')} 17:00 · $_busk');

    // Tek günlük seans kaydı (Cuma) gün listesine bakılmadan; İngilizce gövde.
    (svc, calls) = await service(
      {
        'GET /kayitlarim': () => [_kayit('seans', from: '2026-12-18', to: '2026-12-18', days: const [], start: '18:00:00')],
      },
      now: evening,
      lang: 'en',
    );
    lessons = await slides(svc);
    expect(lessons.single.startsAt, DateTime(2026, 12, 18, 18));
    expect(lessons.single.body, '${Fmt.weekdayShort(DateTime(2026, 12, 18), 'en')} 18:00 · $_busk');

    (svc, calls) = await service(
      {
        'GET /kayitlarim': () => [
          _kayit('yarin', days: [3], start: '10:00:00'),
        ],
      },
      now: evening,
      lang: 'en',
    );
    expect((await slides(svc)).single.body, 'Tomorrow 10:00 · $_busk');
  });

  test('kayıt yoksa, dersler 7 günden uzaksa ya da liste okunamazsa halka yok', () async {
    final now = tuesday.add(const Duration(hours: 14));
    for (final routes in <Map<String, Object? Function()>>[
      {
        'GET /kayitlarim': () => {'kayitlar': <Object?>[]},
      },
      // Yeni dönem Ocak'ta; deneme süresi dersten önce bitiyor; yalnız iptal edilmiş kayıt.
      {
        'GET /kayitlarim': () => [
          _kayit('ocak', from: '2027-01-30', to: '2027-02-21'),
          _kayit('deneme', days: [4], trial: '2026-12-16'),
          _kayit('iptal', durum: 'IPTAL', days: [2], start: '15:00:00'),
        ],
      },
      // Liste okunamadı (404).
      {},
    ]) {
      final (svc, calls) = await service(routes, now: now);
      expect(lessonRing(await svc.ring()), isNull);
      expect(calls.map((c) => c.path), isNot(contains('/programlar/p1')), reason: 'ders yokken program istenmez');
    }
  });
}
