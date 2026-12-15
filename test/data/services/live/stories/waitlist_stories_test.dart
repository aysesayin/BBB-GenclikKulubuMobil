import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_story_service.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Testin "şimdi"si: 15 Aralık 2026 Salı 10:00 (yerel).
final _now = DateTime(2026, 12, 15, 10);

/// `BeklemeTeklifiDto`; son yanıt anı yerel saatten UTC'ye (makinenin saat diliminden bağımsız).
Map<String, Object?> _offer(
  String id,
  DateTime deadline, {
  String program = 'Yüzme Kursu',
  String place = 'Hüdavendigar',
  String? programId,
  String? group,
  DateTime? offered,
}) => {
  'id': id,
  'kayitId': 'k-$id',
  'programId': programId ?? 'p-$id',
  'programAdi': program,
  'tesisAdi': place,
  'teklifTarihi': (offered ?? _now.subtract(const Duration(hours: 1))).toUtc().toIso8601String(),
  'sonYanitZamani': deadline.toUtc().toIso8601String(),
  'grupId': group == null ? null : 'g-$id',
  'grupAdi': group,
};

/// Sahte canlı sunucu: yol → gövde; null dönen yol bağlantı hatası (çevrimdışı), tanımsız yol 404.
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
          final body = route?.call();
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
          if (body == null) return h.reject(DioException.connectionError(requestOptions: o, reason: 'çevrimdışı'));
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

  Future<(LiveStoryService, List<RequestOptions>)> service(
    Map<String, Object? Function()> routes, {
    bool signedIn = true,
    String lang = 'tr',
  }) async {
    final (client, cache, calls) = await _server(routes);
    return (
      LiveStoryService(client, cache: cache, signedIn: () => signedIn, now: () => _now, language: () => lang),
      calls,
    );
  }

  Future<List<StorySlide>> slides(LiveStoryService svc) async =>
      ((await svc.detail(LiveStoryService.waitlist)) as Success<Story>).data.slides;

  bool hasRing(List<HomeStory> ring) => ring.any((h) => h.id == LiveStoryService.waitlist);

  int offerCalls(List<RequestOptions> calls) => calls.where((c) => c.path == '/bekleme-teklifleri').length;

  test('misafir: teklifler istenmez, halka yok', () async {
    final (svc, calls) = await service({
      'GET /bekleme-teklifleri': () => [_offer('t1', DateTime(2026, 12, 16, 18))],
    }, signedIn: false);
    expect(hasRing(await svc.ring()), isFalse);
    expect(offerCalls(calls), 0);
  });

  test(
    'yanıt bekleyen, süresi geçmemiş teklifler; son yanıt anı en yakın önce, en çok üç; Başvurularım açılır',
    () async {
      final (svc, calls) = await service({
        'GET /bekleme-teklifleri': () => [
          _offer('sonra', DateTime(2026, 12, 17, 9, 30), program: 'Hüdavendigar – Tenis – 2. Dönem'),
          _offer('yarin', DateTime(2026, 12, 16, 18), group: 'Salı-Perşembe 17:00', programId: 'p1'),
          // Süresi geçmiş, yanıtlanmış (durum ya da yanıt anı) ve eksik kayıtlar gelmez.
          _offer('gecti', DateTime(2026, 12, 15, 9)),
          {..._offer('kabul', DateTime(2026, 12, 16, 12)), 'durum': 'KABUL'},
          {..._offer('red', DateTime(2026, 12, 16, 12)), 'yanitZamani': '2026-12-15T06:00:00Z'},
          {..._offer('adsiz', DateTime(2026, 12, 16, 12)), 'programAdi': ''},
          {..._offer('tarihsiz', DateTime(2026, 12, 16, 12)), 'sonYanitZamani': null},
          _offer('bugun', DateTime(2026, 12, 15, 20), offered: DateTime(2026, 12, 14, 20)),
          // Dördüncü: üçten sonrası gösterilmez.
          _offer('en-son', DateTime(2026, 12, 19, 12)),
        ],
        // Programın dalı, kategorisi ve başlangıcı detaydan; detayı okunamayan teklif bunlarsız gösterilir.
        'GET /programlar/p1': () => {
          'id': 'p1',
          'ad': 'Yüzme Kursu',
          'kategoriAdi': 'Spor Okulu',
          'sporDaliSlug': 'yuzme',
          'baslangicTarihi': '2027-01-05',
          'baslangicSaati': '17:00:00',
        },
      });
      final ring = await svc.ring();
      final item = ring.singleWhere((h) => h.id == LiveStoryService.waitlist);
      expect((item.kind, item.icon, item.badge, item.segments), ('waitlist', 'bell', '', 3));
      // Kişiye özel ve süreli: halkalardan önce gelir.
      expect(ring.first.id, LiveStoryService.waitlist);

      final s = await slides(svc);
      expect(s.map((e) => e.id), ['teklif-bugun', 'teklif-yarin', 'teklif-sonra']);
      expect(s.map((e) => e.body), [
        "Hüdavendigar · bugün 20:00'ye kadar onayla",
        "Hüdavendigar · yarın 18:00'e kadar onayla",
        "Hüdavendigar · 17 Aralık 09:30'a kadar onayla",
      ]);
      final first = s[1];
      expect(
        (first.tag, first.title, first.ctaLabel, first.theme, first.art, first.place, first.stamp),
        ('app.waitlist', 'Yüzme Kursu', 'app.confirmSpot', 'fresh', 'waitlist', 'Hüdavendigar', 'Salı-Perşembe 17:00'),
      );
      expect((first.motif, first.label, first.startsAt), ('yuzme', 'Spor Okulu', DateTime(2027, 1, 5, 17)));
      expect(
        (first.endsAt?.toLocal(), first.publishedAt?.toLocal()),
        (DateTime(2026, 12, 16, 18), DateTime(2026, 12, 15, 9)),
      );
      expect(first.link, const AppLink(type: 'applications', id: 'yarin'));
      expect(routeForLink(first.link!), '/profil/basvurularim');
      // Başlıkta tesis adı tekrarlanmaz; detayı olmayan programda dal, kategori ve başlangıç boş.
      expect((s[2].title, s[2].motif, s[2].label, s[2].startsAt), ('Tenis – 2. Dönem', '', '', null));
      expect(offerCalls(calls), 1);

      // Segment kimliğiyle gelen bağlantı yalnız o segmenti açar.
      final one = await svc.detail('teklif-yarin');
      expect((one as Success<Story>).data.slides.single.id, 'teklif-yarin');
    },
  );

  test('İngilizce gövde', () async {
    final (svc, _) = await service({
      'GET /bekleme-teklifleri': () => [_offer('t1', DateTime(2026, 12, 16, 18))],
    }, lang: 'en');
    await svc.ring();
    expect((await slides(svc)).single.body, 'Hüdavendigar · confirm by 18:00 tomorrow');
  });

  test('teklif yok → halka yok', () async {
    final (svc, calls) = await service({'GET /bekleme-teklifleri': () => <Object?>[]});
    expect(hasRing(await svc.ring()), isFalse);
    expect(offerCalls(calls), 1);
    expect(await svc.detail(LiveStoryService.waitlist), isA<Failure<Story>>());
  });

  test('yalnız süresi geçmiş teklif → halka yok', () async {
    final (svc, _) = await service({
      'GET /bekleme-teklifleri': () => [_offer('t1', DateTime(2026, 12, 15, 9, 59))],
    });
    expect(hasRing(await svc.ring()), isFalse);
  });

  test('bağlantı hatası → halka yok; önceki liste önbellekten gösterilmez (bu arada yanıtlanmış olabilir)', () async {
    var fail = false;
    final (svc, _) = await service({
      'GET /bekleme-teklifleri': () => fail ? null : [_offer('t1', DateTime(2026, 12, 16, 18))],
    });
    expect(hasRing(await svc.ring()), isTrue);
    fail = true;
    expect(hasRing(await svc.ring()), isFalse);
    // Bozuk yanıt da halkayı düşürür, diğer halkalar etkilenmez.
    final (broken, _) = await service({'GET /bekleme-teklifleri': () => 'bozuk'});
    expect(hasRing(await broken.ring()), isFalse);
  });
}
