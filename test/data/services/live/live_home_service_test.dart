import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ana sayfa akışının hızı: yanıt vermeyen ek bölüm beklenmez, BU'AN tazelemesi yalnız kendi uçlarını ister.
/// Blokların içeriği: content_live_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // BU'AN bölümleri yalnız canlı modda istenir (LiveFeatures).
  final backend = ApiConfig.backend;
  setUp(() => ApiConfig.backend = ApiBackend.live);
  tearDown(() => ApiConfig.backend = backend);

  const user = SessionUser(id: 'u1', firstName: 'Deniz', lastName: 'Kaya');

  Future<(DioClient, List<String>)> client(Map<String, Object?> routes) async {
    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      calls.add(o.path);
      if (routes.containsKey(o.path)) return h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: routes[o.path]), true);
      final res = Response<Object?>(requestOptions: o, statusCode: 404, data: {'title': 'yok', 'status': 404});
      h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
    }));
    return (DioClient(dio: dio, cache: await CacheStore.create(), envelope: false), calls);
  }

  test('geç kalan ek bölüm hazır sayfayı bekletmez; gelince ayrıca verilir', () {
    fakeAsync((async) {
      final stories = Completer<List<HomeStory>>();
      late final LiveHomeService svc;
      HomeFeed? feed;
      unawaited(client({'/tesisler': const <Object>[]}).then((c) async {
        svc = LiveHomeService(c.$1, currentUser: () => user, unreadCount: () async => 2, stories: () => stories.future);
        feed = ((await svc.home()) as Success<HomeFeed>).data;
      }));
      async.elapse(LiveHomeService.optionalTimeout - const Duration(milliseconds: 100));
      expect(feed, isNull);
      async.elapse(const Duration(milliseconds: 200));
      expect(feed?.unreadCount, 2);
      expect(feed?.stories, isEmpty);

      // Yalnız geç kalan bölüm beklenir; hikâyeler 7 saniyede gelse de kaybolmaz.
      final late = svc.lateSections(feed!);
      expect(late.keys, [HomeSection.stories]);
      HomeFeed? arrived;
      unawaited(late[HomeSection.stories]!.then((f) => arrived = f));
      async.elapse(const Duration(seconds: 7));
      expect(arrived, isNull);
      stories.complete(const [HomeStory(id: 'firsatlar', label: 'Fırsatlar')]);
      async.flushMicrotasks();
      expect(HomeSection.stories.copy(feed!, arrived!), feed!.copyWith(stories: const [HomeStory(id: 'firsatlar', label: 'Fırsatlar')]));
    });
  });

  test('hepsi zamanında gelirse beklenen bölüm yok', () async {
    final (c, _) = await client({'/tesisler': const <Object>[]});
    final svc = LiveHomeService(c, stories: () async => const [HomeStory(id: 'haberler', label: 'Haberler')]);
    final feed = ((await svc.home()) as Success<HomeFeed>).data;
    expect(feed.stories.single.id, 'haberler');
    expect(svc.lateSections(feed), isEmpty);
  });

  const shown = HomeFeed(unreadCount: 4, streak: 7, wallet: HomeWallet(balance: 100));

  test("BU'AN tazelemesi: etkinlik, tesis, slider, proje istenmez; okunamayan bölüm eskisi gibi kalır", () async {
    final (c, calls) = await client({
      '/buan/gorevler': const <Object>[],
      '/hediye-pazari': const {'etkin': true},
    });
    final r = await LiveHomeService(c, currentUser: () => user).refreshBuan(shown);
    expect((r as Success<HomeFeed>).data, shown);
    expect(calls, isNotEmpty);
    expect(calls, isNot(anyElement(anyOf('/tesisler', '/programlar', '/icerik/anasayfa', '/icerik/duyurular', '/projeler', '/firsatlar'))));
  });

  test("BU'AN tazelemesi: görevler okunamazsa hata (ekrandaki veri kalır)", () async {
    final (c, _) = await client(const {});
    expect(await LiveHomeService(c, currentUser: () => user).refreshBuan(shown), isA<Failure<HomeFeed>>());
  });

  group('oturumun profil görseli akışla tazelenir', () {
    Future<SessionController> signedIn({String? avatarUrl}) async {
      final session = SessionController(secure: _Secure(), cache: await CacheStore.create());
      await session.signIn(
        accessToken: 'a',
        refreshToken: 'r',
        user: SessionUser(id: 'u1', firstName: 'Deniz', lastName: 'Kaya', avatarUrl: avatarUrl),
      );
      return session;
    }

    test('sitede seçilen görsel oturuma yazılır; kaldırılan görsel silinir', () async {
      final (c, _) = await client({'/profil': {'id': 'u1', 'avatarUrl': 'https://hesap.test/a1.webp'}});
      final session = await signedIn();
      await LiveHomeService.syncAvatar(c, session);
      expect(session.user?.avatarUrl, 'https://hesap.test/a1.webp');

      final (none, _) = await client({'/profil': {'id': 'u1', 'avatarUrl': null}});
      await LiveHomeService.syncAvatar(none, session);
      expect(session.user?.avatarUrl, isNull);
    });

    test('profil okunamazsa eldeki görsel kalır', () async {
      final (c, _) = await client({});
      final session = await signedIn(avatarUrl: 'https://hesap.test/a1.webp');
      await LiveHomeService.syncAvatar(c, session);
      expect(session.user?.avatarUrl, 'https://hesap.test/a1.webp');
    });

    test('istek sürerken uygulamada değişen görselin üstüne eski yanıt yazılmaz', () async {
      final (c, _) = await client({'/profil': {'id': 'u1', 'avatarUrl': 'https://hesap.test/a1.webp'}});
      final session = await signedIn(avatarUrl: 'https://hesap.test/a1.webp');
      final sync = LiveHomeService.syncAvatar(c, session);
      await session.updateAvatar('https://hesap.test/a2.webp');
      await sync;
      expect(session.user?.avatarUrl, 'https://hesap.test/a2.webp');
    });

    test('akış girişli kişide tazeler ama beklemez; misafirde istek yok', () async {
      final (c, _) = await client({'/tesisler': const <Object>[]});
      var calls = 0;
      Future<void> refresh() {
        calls++;
        return Completer<void>().future;
      }

      expect(await LiveHomeService(c, currentUser: () => user, refreshUser: refresh).home(), isA<Success<HomeFeed>>());
      expect(calls, 1);
      await LiveHomeService(c, refreshUser: refresh).home();
      expect(calls, 1);
    });
  });
}

class _Secure extends Mock implements SecureStorage {
  @override
  Future<void> saveTokens({required String access, required String refresh, DateTime? accessExpiry, String? sessionId}) async {}
}
