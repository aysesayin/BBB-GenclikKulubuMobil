import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_opportunity_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/opportunity_favorite_migration.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Eski sürümün cihazdaki favori fırsatlarının hesaba bir kerelik geçişi (web `docs/entegrasyon/mobil-firsat.md`).
void main() {
  late CacheStore cache;
  late SessionController session;
  late List<RequestOptions> calls;

  /// Sunucu: hesaptaki FIRSAT favorileri [onServer]; `POST favori` aç/kapa, [missing] 404, [flaky] 503.
  late Set<String> onServer;
  late Set<String> missing;
  late Set<String> flaky;
  var listFails = false;
  Completer<void>? gate;

  Future<LiveOpportunityService> service() async {
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) async {
          calls.add(o);
          Response<Object?> ok(Object? data) => Response(requestOptions: o, statusCode: 200, data: data);
          void fail(int code, String kod) => h.reject(
            DioException(
              requestOptions: o,
              response: Response(requestOptions: o, statusCode: code, data: {'status': code, 'kod': kod}),
              type: DioExceptionType.badResponse,
            ),
            true,
          );
          if (o.method == 'GET' && o.path == '/favorilerim') {
            await gate?.future;
            if (listFails) return fail(503, 'gecici');
            return h.resolve(ok([for (final id in onServer) {'id': 'f-$id', 'hedefTipi': 'FIRSAT', 'hedefId': id}]));
          }
          if (o.method == 'POST' && o.path == '/favori') {
            final id = (o.data as Map)['hedefId'] as String;
            if (missing.contains(id)) return fail(404, 'favori.hedef_bulunamadi');
            if (flaky.contains(id)) return fail(503, 'gecici');
            final now = !onServer.remove(id);
            if (now) onServer.add(id);
            return h.resolve(ok({'basarili': true, 'favoride': now}));
          }
          fail(404, 'yok');
        },
      ),
    );
    return LiveOpportunityService(DioClient(dio: dio, cache: cache, envelope: false), cache: cache);
  }

  Future<void> signIn(String id) =>
      session.signIn(accessToken: 'a', refreshToken: 'r', user: SessionUser(id: id, firstName: 'A', lastName: 'B'));

  List<RequestOptions> posts() => calls.where((c) => c.method == 'POST').toList();
  List<String> local() => cache.readList(LiveOpportunityService.favoritesKey);

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      LiveOpportunityService.favoritesKey: ['o1', 'o2', 'o3', 'o4'],
    });
    FlutterSecureStorage.setMockInitialValues({});
    cache = await CacheStore.create();
    session = SessionController(secure: SecureStorage(), cache: cache);
    calls = [];
    onServer = {'o2'};
    missing = {'o3'};
    flaky = {};
    listFails = false;
    gate = null;
  });

  test('favoride olan ASLA gönderilmez; 404 atlanır; bitince yerel liste silinir', () async {
    await signIn('u1');
    final m = OpportunityFavoriteMigration(session: session, cache: cache, service: await service());
    await m.run();
    expect(calls.first.path, '/favorilerim');
    expect(calls.first.queryParameters, {'hedefTipi': 'FIRSAT'});
    expect(posts().map((c) => (c.data as Map)['hedefId']), ['o1', 'o3', 'o4'], reason: 'o2 zaten favoride');
    expect(posts().every((c) => (c.data as Map)['hedefTipi'] == 'FIRSAT'), isTrue);
    expect(onServer, {'o1', 'o2', 'o4'});
    expect(local(), isEmpty);
    expect(cache.readString(OpportunityFavoriteMigration.ownerKey), isNull);
  });

  test('geçici hatada kimlik cihazda kalır, sonraki açılışta yalnız o yeniden denenir', () async {
    flaky = {'o4'};
    await signIn('u1');
    final m = OpportunityFavoriteMigration(session: session, cache: cache, service: await service());
    await m.run();
    expect(local(), ['o4']);
    expect(cache.readString(OpportunityFavoriteMigration.ownerKey), 'u1');
    calls.clear();
    flaky = {};
    await m.run();
    expect(posts().map((c) => (c.data as Map)['hedefId']), ['o4']);
    expect(local(), isEmpty);
    expect(onServer, {'o1', 'o2', 'o4'});
  });

  test('hesap listesi okunamazsa hiçbir şey gönderilmez, liste korunur', () async {
    listFails = true;
    await signIn('u1');
    await OpportunityFavoriteMigration(session: session, cache: cache, service: await service()).run();
    expect(posts(), isEmpty);
    expect(local(), ['o1', 'o2', 'o3', 'o4']);
  });

  test('misafirde çalışmaz; girişte tetiklenir', () async {
    await session.restore();
    final m = OpportunityFavoriteMigration(session: session, cache: cache, service: await service())..start();
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
    await signIn('u1');
    await m.run(); // girişin tetiklediği geçişi bekler
    expect(local(), isEmpty);
    m.dispose();
  });

  test('tek uçuş: eş zamanlı tetikler aynı geçişi bekler, istekler bir kez gider', () async {
    await signIn('u1');
    gate = Completer<void>();
    final m = OpportunityFavoriteMigration(session: session, cache: cache, service: await service());
    final a = m.run();
    final b = m.run();
    gate!.complete();
    await Future.wait([a, b]);
    expect(calls.where((c) => c.path == '/favorilerim'), hasLength(1));
    expect(posts(), hasLength(3));
  });

  test('liste başka hesabın (yarıda kalmış geçiş): bu hesaba taşınmaz, silinir', () async {
    flaky = {'o4'};
    await signIn('u1');
    final m = OpportunityFavoriteMigration(session: session, cache: cache, service: await service());
    await m.run();
    expect(local(), ['o4']);
    await session.signOut();
    calls.clear();
    flaky = {};
    await signIn('u2');
    await m.run();
    expect(posts(), isEmpty, reason: 'u1’in listesi u2’ye gönderilmez');
    expect(local(), isEmpty);
    expect(cache.readString(OpportunityFavoriteMigration.ownerKey), isNull);
  });

  test('oturum geçiş sırasında değişirse kalanlar cihazda bırakılır', () async {
    await signIn('u1');
    final svc = await service();
    final m = OpportunityFavoriteMigration(session: session, cache: cache, service: svc);
    gate = Completer<void>();
    final run = m.run();
    await Future<void>.delayed(Duration.zero);
    await session.signOut();
    gate!.complete();
    await run;
    expect(posts(), isEmpty);
    expect(local(), ['o1', 'o2', 'o3', 'o4']);
  });
}
