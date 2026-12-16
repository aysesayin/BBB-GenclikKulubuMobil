import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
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

Map<String, Object?> _program(
  String id,
  String place,
  String branch, {
  String opened = '2026-11-29T21:00:00Z',
  String kod = 'ACIK',
  String doluluk = 'YER_VAR',
}) => {
  'id': id,
  'ad': '$place – $branch – 5. Dönem',
  'tesisAdi': place,
  'baslangicTarihi': '2027-01-30',
  'bitisTarihi': '2027-02-21',
  'kayitDurumu': {'kod': kod, 'satisBaslangici': opened},
  'doluluk': doluluk,
};

/// Ücretsiz program (`ucretliMi: false`), dal adresiyle.
Map<String, Object?> _free(
  String id,
  String place,
  String slug, {
  String opened = '2026-11-29T21:00:00Z',
  String kod = 'ACIK',
}) => {..._program(id, place, slug, opened: opened, kod: kod), 'sporDaliSlug': slug, 'ucretliMi': false};

/// Ücretli program (`ucretliMi: true`).
Map<String, Object?> _paid(String id, String place, String slug, {String opened = '2026-11-29T21:00:00Z'}) => {
  ..._program(id, place, slug, opened: opened),
  'sporDaliSlug': slug,
  'ucretliMi': true,
  'ucret': 500,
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
                response: Response(
                  requestOptions: o,
                  statusCode: 404,
                  data: {'title': 'yok', 'status': 404, 'kod': 'yok'},
                ),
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

  Future<LiveStoryService> service(List<Object?> open, {Set<String> interests = const {}}) async {
    final (client, cache, _) = await _server({'GET /programlar?kayit': () => _page(open)});
    return LiveStoryService(client, cache: cache, now: () => DateTime(2026, 12, 15), interests: () async => interests);
  }

  Future<List<StorySlide>> slides(LiveStoryService svc, String id) async =>
      ((await svc.detail(id)) as Success<Story>).data.slides;

  // Diğer kaynaklar (görevler, anketler, hafta sonu…) bu sunucuda boş ya da 404 olabilir: yalnız ilgili halkalara bakılır.
  Future<List<String>> courseRings(LiveStoryService svc) async => [
    for (final s in await svc.ring())
      if (s.id == LiveStoryService.registrations || s.id == LiveStoryService.freeCourses) s.id,
  ];

  // Kayıt açık halkasını dolduran, ücretsizlerden yeni ücretli programlar (farklı tesislerde).
  final newerPaid = [
    _paid('p1', 'Merinos', 'tenis', opened: '2026-12-10T08:00:00Z'),
    _paid('p2', 'Nilüfer', 'basketbol', opened: '2026-12-09T08:00:00Z'),
    _paid('p3', 'Osmangazi', 'voleybol', opened: '2026-12-08T08:00:00Z'),
  ];

  test('yalnız ücretsiz ve başvurulabilen programlar; kart Ücretsiz rozetli, program ekranına açılır', () async {
    final svc = await service([
      ...newerPaid,
      _free('gures', 'Acemler BUSKİ', 'gures'),
      _free('davet', 'Gürsu', 'yuzme', kod: 'DAVETLI'),
      {..._free('dolu', 'Kestel', 'judo'), 'doluluk': 'DOLU'},
      {..._program('belirsiz', 'Millet', 'karate'), 'sporDaliSlug': 'karate'},
      {..._free('yuzme', 'Fethiye', 'yuzme', opened: '2026-11-25T21:00:00Z'), 'minYas': 6, 'maksYas': 13},
    ]);
    final ring = await svc.ring();
    final ringItem = ring.singleWhere((s) => s.id == LiveStoryService.freeCourses);
    expect((ringItem.kind, ringItem.icon, ringItem.badge, ringItem.segments), ('free', 'gift', '', 2));

    final free = await slides(svc, LiveStoryService.freeCourses);
    // Ücretli, davetli, dolu ve ücret bilgisi olmayan program gelmez.
    expect(free.map((s) => s.id), ['ucretsiz-gures', 'ucretsiz-yuzme']);
    expect(free.every((s) => s.free), isTrue);
    final first = free.first;
    expect(
      (first.tag, first.title, first.body, first.ctaLabel, first.art, first.motif),
      ('app.free', 'gures – 5. Dönem', 'Acemler BUSKİ · 30 Ocak – 21 Şubat', 'app.register', 'registration', 'gures'),
    );
    expect(first.link, const AppLink(type: 'event', id: 'gures'));
    expect((free[1].minAge, free[1].maxAge), (6, 13));
    // Kayıt açık halkasında (ücretli) rozet yok.
    final open = await slides(svc, LiveStoryService.registrations);
    expect(open.map((s) => (s.id, s.free)), [('kayit-p1', false), ('kayit-p2', false), ('kayit-p3', false)]);
    // Segment kimliğiyle gelen bağlantı yalnız o segmenti açar.
    final single = ((await svc.detail('ucretsiz-yuzme')) as Success<Story>).data;
    expect(single.slides.map((s) => s.id), ['ucretsiz-yuzme']);
  });

  test('çeşitlilik: önce farklı tesis ve farklı branş, en yeni açılan önce; Kayıt açıktaki tekrar etmez', () async {
    // Canlıdaki gibi: üç güreş, aynı tesiste judo ve karate, dört havuzda yüzme (biri en yeni, üçü en eski).
    final svc = await service([
      _free('gur-ace', 'Acemler', 'gures'),
      _free('gur-hku', 'Hatice Kübra', 'gures'),
      _free('gur-vak', 'Vakıf Bera', 'gures'),
      _free('judo-vak', 'Vakıf Bera', 'judo'),
      _free('karate-vak', 'Vakıf Bera', 'karate'),
      _free('yuz-fet', 'Fethiye', 'yuzme', opened: '2026-11-25T21:00:00Z'),
      _free('yuz-gur', 'Gürsu', 'yuzme', opened: '2026-11-25T21:00:00Z'),
      _free('yuz-kes', 'Kestel', 'yuzme', opened: '2026-11-25T21:00:00Z'),
      _free('yuz-mih', 'Mihraplı', 'yuzme', opened: '2026-12-01T21:00:00Z'),
    ]);
    expect(await courseRings(svc), [LiveStoryService.registrations, LiveStoryService.freeCourses]);
    // Kayıt açık halkası her tesisin en yenisini alır.
    expect((await slides(svc, LiveStoryService.registrations)).map((s) => s.id), [
      'kayit-yuz-mih',
      'kayit-gur-ace',
      'kayit-gur-hku',
    ]);
    // Aday sırası: yuz-mih, gur-ace, judo-vak (tesis ve branş yeni); gur-hku, yuz-fet, yuz-gur (tesis yeni).
    // Kayıt açıktakiler çıkınca: judo-vak, yuz-fet, yuz-gur.
    final free = await slides(svc, LiveStoryService.freeCourses);
    expect(free.map((s) => s.id), ['ucretsiz-judo-vak', 'ucretsiz-yuz-fet', 'ucretsiz-yuz-gur']);
  });

  test('her tesisten biri önce; aynı tesiste branşı yeni olan tekrarlayandan önce gelir', () async {
    final svc = await service([
      ...newerPaid,
      _free('vak-gures', 'Vakıf Bera', 'gures'),
      _free('vak-gures2', 'Vakıf Bera', 'gures'),
      _free('vak-judo', 'Vakıf Bera', 'judo', opened: '2026-11-20T21:00:00Z'),
      _free('ace-gures', 'Acemler', 'gures', opened: '2026-11-10T21:00:00Z'),
    ]);
    await svc.ring();
    final free = await slides(svc, LiveStoryService.freeCourses);
    expect(free.map((s) => s.id), ['ucretsiz-vak-gures', 'ucretsiz-ace-gures', 'ucretsiz-vak-judo']);
  });

  test('ilgi alanına uyan ücretsiz kurs daha yeni açılanın önüne geçer', () async {
    final rows = [
      for (final (i, place) in ['Merinos', 'Nilüfer', 'Osmangazi'].indexed)
        {..._paid('d$i', place, 'yuruyus', opened: '2026-12-1${i}T08:00:00Z'), 'kategoriAdi': 'Doğa Yürüyüşü'},
      _free('yuz', 'Fethiye', 'yuzme', opened: '2026-12-01T08:00:00Z'),
      {..._free('kamp', 'Gökçınar', '', opened: '2026-11-01T08:00:00Z'), 'kategoriAdi': 'Gençlik Kampı'},
    ];
    var svc = await service(rows);
    await svc.ring();
    expect((await slides(svc, LiveStoryService.freeCourses)).map((s) => s.id), ['ucretsiz-yuz', 'ucretsiz-kamp']);

    svc = await service(rows, interests: {'DOGA'});
    await svc.ring();
    expect((await slides(svc, LiveStoryService.freeCourses)).map((s) => s.id), ['ucretsiz-kamp', 'ucretsiz-yuz']);
  });

  test('ücretsiz program yoksa ya da tamamı Kayıt açıkta gösteriliyorsa halka yok', () async {
    var svc = await service([
      _paid('p1', 'Merinos', 'tenis'),
      _paid('p2', 'Nilüfer', 'basketbol'),
      _free('davet', 'Gürsu', 'yuzme', kod: 'DAVETLI'),
    ]);
    expect(await courseRings(svc), [LiveStoryService.registrations]);
    expect((await svc.detail(LiveStoryService.freeCourses)).dataOrNull, isNull);

    // Tek ücretsiz kurs Kayıt açık halkasında zaten var.
    svc = await service([_free('gures', 'Acemler', 'gures')]);
    expect(await courseRings(svc), [LiveStoryService.registrations]);
  });
}
