import 'dart:convert';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/live_dio.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_cart_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_event_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_search_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/cart_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/content_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/profile_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/registration_mappers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sahte canlı sunucu: istekleri kaydeder, yanıtı [respond] verir (null → bağlantı hatası).
class _Server implements HttpClientAdapter {
  _Server(this.respond);

  ResponseBody? Function(RequestOptions o) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(o);
    final r = respond(o);
    if (r == null) throw DioException.connectionError(requestOptions: o, reason: 'çevrimdışı');
    return r;
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, {int status = 200}) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Map<String, dynamic> _program({bool staff = false}) => {
  'id': '11111111-1111-1111-1111-111111111111',
  'ad': 'Personel Yoga',
  'kategoriAdi': 'Spor',
  'kategoriTipi': 'ETKINLIK',
  'baslangicTarihi': '2027-01-10',
  'hedefKitle': staff ? 'PERSONEL' : 'HERKES',
  'hedefKurumlar': staff ? ['buski'] : <String>[],
  'personeleOzel': staff,
  'kayitDurumu': {'kod': 'ACIK'},
};

/// Personele özel program, indirim önizlemesi ve profil görseli (mobil-program-kayit §7–§8, değişiklik defteri
/// 2026-12-24).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('eşleme', () {
    test('personeleOzel → staffOnly (liste kartı, ayrıntı, kayıt durumu); alan yoksa false', () {
      expect(RegistrationMappers.status(_program(staff: true)).staffOnly, isTrue);
      expect(RegistrationMappers.status(_program()).staffOnly, isFalse);
      expect(RegistrationMappers.status(const {'kayitDurumu': {'kod': 'ACIK'}}).staffOnly, isFalse);
      expect(ContentMappers.eventItem(_program(staff: true)).registration!.staffOnly, isTrue);
      expect(ContentMappers.eventDetail(_program(staff: true)).registration!.staffOnly, isTrue);
      expect(ContentMappers.eventDetail(_program()).registration!.staffOnly, isFalse);
    });

    test('şartlarda HEDEF_KITLE EKSIK → hedef kitle dışı; SAGLANIYOR ya da madde yoksa değil', () {
      Map<String, dynamic> sartlar(String durum) => {
        'maddeler': [
          {'kriterId': 'k1', 'tip': 'YAS', 'durum': 'SAGLANIYOR'},
          {'kriterId': 'k2', 'tip': 'HEDEF_KITLE', 'zorunlu': true, 'durum': durum},
        ],
      };
      expect(ConditionMappers.conditions(sartlar('EKSIK')).outsideAudience, isTrue);
      expect(ConditionMappers.conditions(sartlar('SAGLANIYOR')).outsideAudience, isFalse);
      expect(ConditionMappers.conditions(const {'maddeler': []}).outsideAudience, isFalse);
      expect(ConditionItem.audienceReasonCode, 'uygunluk.hedef_kitle');
    });

    test('indirim önizlemesi: satırlar, tutarlar (sayı ya da metin); kodsuz ve sıfır satır atılır', () {
      final p = CartMappers.discountPreview({
        'indirimsizFiyat': 1000,
        'toplamIndirim': '200.5',
        'nihaiFiyat': 799.5,
        'tavanUygulandi': true,
        'indirimler': [
          {'kod': 'PERSONEL_INDIRIMI', 'ad': 'Personel indirimi', 'tutar': 200},
          {'kod': 'KARDES', 'ad': 'Kardeş indirimi', 'tutar': '0.5'},
          {'kod': 'SIFIR', 'ad': 'Sıfır', 'tutar': 0},
          {'kod': '', 'ad': 'Kodsuz', 'tutar': 10},
        ],
      });
      expect((p.listPrice, p.totalDiscount, p.finalPrice, p.capped), (1000, 200.5, 799.5, true));
      expect(p.lines, const [
        DiscountLine(code: 'PERSONEL_INDIRIMI', name: 'Personel indirimi', amount: 200),
        DiscountLine(code: 'KARDES', name: 'Kardeş indirimi', amount: 0.5),
      ]);
      expect(p.lines.first.isStaff, isTrue);
      expect(CartMappers.discountPreview(const {'indirimler': []}).lines, isEmpty);
      expect(CartMappers.discountPreview(const {}).lines, isEmpty);
    });

    test('aynı kayıttaki dökümler koda göre toplanır (site indirimSatirlari)', () {
      const a = DiscountPreview(lines: [DiscountLine(code: 'PERSONEL_INDIRIMI', amount: 100.1)]);
      const b = DiscountPreview(lines: [DiscountLine(code: 'PERSONEL_INDIRIMI', amount: 20.2), DiscountLine(code: 'X', amount: 0)]);
      expect(DiscountPreview.mergeLines([a, b]), const [DiscountLine(code: 'PERSONEL_INDIRIMI', amount: 120.3)]);
    });

    test('tutar sorgu değeri: nokta ayraç, gereksiz sıfır yok', () {
      expect(CartMappers.amountParam(1000), '1000');
      expect(CartMappers.amountParam(1000.0), '1000');
      expect(CartMappers.amountParam(149.9), '149.9');
      expect(CartMappers.amountParam(149.05), '149.05');
    });

    test('profil avatarUrl: yalnız mutlak HTTPS; boş, null ya da http → null (baş harfler)', () {
      expect(ProfileMappers.userProfile(const {'id': 'u1', 'avatarUrl': 'https://hesap.test/p.jpg'}).avatarUrl, 'https://hesap.test/p.jpg');
      expect(ProfileMappers.userProfile(const {'id': 'u1', 'avatarUrl': ''}).avatarUrl, isNull);
      expect(ProfileMappers.userProfile(const {'id': 'u1', 'avatarUrl': null}).avatarUrl, isNull);
      expect(ProfileMappers.userProfile(const {'id': 'u1', 'avatarUrl': 'http://hesap.test/p.jpg'}).avatarUrl, isNull);
      expect(ProfileMappers.userProfile(const {'id': 'u1'}).avatarUrl, isNull);
    });
  });

  group('Authorization (personele özel program yalnız kimlikli istekte döner)', () {
    late _Server server;
    late SessionController session;
    late DioClient live;

    Future<void> setup({required bool signedIn}) async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final secure = SecureStorage();
      final cache = await CacheStore.create();
      session = SessionController(secure: secure, cache: cache);
      await session.restore();
      if (signedIn) {
        await session.signIn(accessToken: 'a0', refreshToken: 'r0', user: const SessionUser(id: 'p1', firstName: 'Ece', lastName: 'K'));
      }
      server = _Server((o) {
        if (o.path == LiveEndpoints.categories) return _json(const []);
        if (o.path == LiveEndpoints.search) return _json(const {'gruplar': []});
        return _json({'kayitlar': [_program(staff: true)]});
      });
      final dio = createLiveDio(baseUrl: 'https://live.test/api/v1', secure: secure, session: session, adapter: server);
      live = DioClient(
        dio: dio,
        cache: cache,
        envelope: false,
        cacheOwner: () => session.isAuthenticated ? session.user?.id : null,
      );
    }

    String? auth(String path) => server.requests.lastWhere((r) => r.path == path).headers['Authorization'] as String?;

    test('oturum varken program listesi, ayrıntı ve arama Bearer ile gider', () async {
      await setup(signedIn: true);
      final events = LiveEventService(live);
      await events.feed(from: DateTime(2027), to: DateTime(2027, 2));
      await events.detail('11111111-1111-1111-1111-111111111111');
      await LiveSearchService(live).grouped('yoga');
      expect(auth(LiveEndpoints.programs), 'Bearer a0');
      expect(auth(LiveEndpoints.program('11111111-1111-1111-1111-111111111111')), 'Bearer a0');
      expect(auth(LiveEndpoints.search), 'Bearer a0');
    });

    test('misafirde Authorization yok', () async {
      await setup(signedIn: false);
      await LiveEventService(live).feed(from: DateTime(2027), to: DateTime(2027, 2));
      await LiveSearchService(live).grouped('yoga');
      expect(auth(LiveEndpoints.programs), isNull);
      expect(auth(LiveEndpoints.search), isNull);
    });
  });

  group('önbellek kişiye göre ayrılır', () {
    late _Server server;
    String? owner;
    late DioClient live;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      owner = 'personel-1';
      server = _Server((o) => _json({'kayitlar': [_program(staff: true)]}));
      live = DioClient(
        dio: Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))..httpClientAdapter = server,
        cache: await CacheStore.create(),
        envelope: false,
        cacheOwner: () => owner,
      );
    });

    Future<ApiResult<List<Map<String, dynamic>>>> programs() =>
        live.get(LiveEndpoints.programs, parse: (d) => Json.list(d, (j) => j), cacheKey: 'events');

    test('personelin listesi bağlantısızken misafire ve başka kişiye önbellekten verilmez', () async {
      expect((await programs()).dataOrNull, hasLength(1));
      await Future<void>.delayed(Duration.zero); // önbelleğe yazma beklenmez
      server.respond = (_) => null; // bağlantı yok

      final own = await programs();
      expect(own, isA<Success<List<Map<String, dynamic>>>>());
      expect((own as Success).fromCache, isTrue);
      expect(live.cached('events', parse: (d) => Json.list(d, (j) => j)), hasLength(1));

      owner = null; // çıkış: misafir
      expect(await programs(), isA<Failure<List<Map<String, dynamic>>>>());
      expect(live.cached('events', parse: (d) => Json.list(d, (j) => j)), isNull);

      owner = 'vatandas-2'; // başka kişi
      expect(await programs(), isA<Failure<List<Map<String, dynamic>>>>());
      expect(live.cached('events', parse: (d) => Json.list(d, (j) => j)), isNull);
    });
  });

  group('ayrıntı 404 (olmayan ya da kişiye görünmeyen program)', () {
    test('NotFoundException döner; önceki kişinin önbelleğine düşmez', () async {
      SharedPreferences.setMockInitialValues({});
      String? owner = 'personel-1';
      const id = '11111111-1111-1111-1111-111111111111';
      final server = _Server((o) => _json(_program(staff: true)));
      final live = DioClient(
        dio: Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))..httpClientAdapter = server,
        cache: await CacheStore.create(),
        envelope: false,
        cacheOwner: () => owner,
      );
      final events = LiveEventService(live);
      expect((await events.detail(id)).dataOrNull?.registration?.staffOnly, isTrue);
      await Future<void>.delayed(Duration.zero);

      owner = null;
      server.respond = (_) => _json({'status': 404, 'title': 'Program bulunamadı.', 'kod': 'program.bulunamadi'}, status: 404);
      final r = await events.detail(id);
      expect(r, isA<Failure<Object?>>());
      final failure = r as Failure;
      expect(failure.error, isA<NotFoundException>());
      expect(failure.cached, isNull);
    });
  });

  group('indirim önizlemesi (canlı)', () {
    late _Server server;
    late LiveCartService cart;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      server = _Server(
        (o) => _json({
          'indirimsizFiyat': 1000,
          'toplamIndirim': 0,
          'nihaiFiyat': 1000,
          'indirimler': [],
          'tavanUygulandi': false,
        }),
      );
      cart = LiveCartService(
        DioClient(
          dio: Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'))..httpClientAdapter = server,
          cache: await CacheStore.create(),
          envelope: false,
        ),
      );
    });

    test('GET indirim/onizleme?programId&tutar&cocukId; indirim kapalıyken döküm boş', () async {
      final r = await cart.discountPreview(programId: 'p1', amount: 1000, childId: 'c1');
      final q = server.requests.single;
      expect(q.method, 'GET');
      expect(q.path, '/indirim/onizleme');
      expect(q.queryParameters, {'programId': 'p1', 'tutar': '1000', 'cocukId': 'c1'});
      expect(r.dataOrNull?.lines, isEmpty);
    });

    test('kendisi için cocukId gönderilmez', () async {
      await cart.discountPreview(programId: 'p1', amount: 149.9);
      expect(server.requests.single.queryParameters, {'programId': 'p1', 'tutar': '149.9'});
    });

    test('çocuk oturumunda 403 → hata (çağıran bölümü gizler)', () async {
      server.respond = (_) => _json({'status': 403, 'kod': 'cocuk.veli_gerekli'}, status: 403);
      final r = await cart.discountPreview(programId: 'p1', amount: 1000);
      expect(r, isA<Failure<DiscountPreview>>());
      expect((r as Failure).error, isA<ForbiddenException>());
    });
  });
}
