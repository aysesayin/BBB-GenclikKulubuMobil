import 'dart:async';
import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/mock_data.g.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/games_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Service extends Mock implements GamesService {}

class _BrokenTour extends Mock implements DailyTourController {}

/// Oyun bitişi: sonuç ne olursa olsun (kazandı, kaybetti, misafir, sunucu hatası) Günün Turu'nda adım biter. Tur
/// hatasız biterse tur puanı arka planda istenir.
void main() {
  late _Service service;
  late CacheStore cache;
  late DailyTourController tour;
  var guest = false;
  // 17 Aralık 2026'nın turu (8 oyunluk havuz, 350*3 % 8 = 2): Bursa Yapbozu, Dörtlü Bul, Hangisi Daha Eski?
  const win = GameFinish(sessionId: 'puzzle-2026-12-17', durationMs: 1000, moves: 12, summary: 'Bursa Yapbozu · 12 hamle');

  setUpAll(() {
    registerFallbackValue(win);
    registerFallbackValue(TourRewardKind.daily);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = _Service();
    cache = await CacheStore.create();
    tour = DailyTourController(cache, clock: () => DateTime(2026, 12, 17, 10));
    guest = false;
  });

  GamesRepositoryImpl repo({DailyTourController? store}) => GamesRepositoryImpl(service, isGuest: () => guest, tour: store ?? tour);

  test('kazanılan oyun: turda adım biter (sonuç ve özetle), sonuç sunucuya gider', () async {
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 100)));
    expect((await repo().finish(GameIds.puzzle, win)).dataOrNull, const GameScoreResult(awarded: 100));
    final step = tour.today!.stepOf(GameIds.puzzle)!;
    expect((step.finished, step.success, step.summary), (true, true, 'Bursa Yapbozu · 12 hamle'));
    verify(() => service.finish(GameIds.puzzle, win)).called(1);
  });

  test('kaybedilen oyun: adım yine biter (kayıp olarak), puan istenmez', () async {
    final lost = win.copyWith(success: false, summary: 'Dörtlü Bul · 4 hata');
    expect((await repo().finish(GameIds.groups, lost)).dataOrNull, const GameScoreResult());
    final step = tour.today!.stepOf(GameIds.groups)!;
    expect((step.finished, step.success, step.detail), (true, false, '4 hata'));
    verifyNever(() => service.finish(any(), any()));
  });

  test('misafir: adım biter, istek yok, giriş gerekli', () async {
    guest = true;
    expect((await repo().finish(GameIds.older, win)).dataOrNull!.signInRequired, isTrue);
    expect(tour.today!.stepOf(GameIds.older)!.finished, isTrue);
    verifyNever(() => service.finish(any(), any()));
  });

  test('sunucu hatası: adım biter, hata yeniden denensin diye döner; yeniden gönderim ilk sonucu değiştirmez', () async {
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    expect(await repo().finish(GameIds.puzzle, win), isA<Failure<GameScoreResult>>());
    await repo().finish(GameIds.puzzle, win.copyWith(summary: 'Bursa Yapbozu · 99 hamle'));
    expect(tour.today!.stepOf(GameIds.puzzle)!.summary, 'Bursa Yapbozu · 12 hamle');
    expect(tour.today!.doneCount, 1);
    verify(() => service.finish(GameIds.puzzle, any())).called(2);
  });

  test('tur yazılamazsa oyunun sonucu yine gönderilir', () async {
    final broken = _BrokenTour();
    when(() => broken.markFinished(any(), any())).thenAnswer((_) async => throw StateError('disk dolu'));
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    expect((await repo(store: broken).finish(GameIds.whereIsIt, win)).dataOrNull!.awarded, 50);
    verify(() => broken.markFinished(GameIds.whereIsIt, win)).called(1);
  });

  test('tur yazılamazsa misafirde de giriş istenir, kayıpta puan istenmez', () async {
    final broken = _BrokenTour();
    when(() => broken.markFinished(any(), any())).thenThrow(StateError('senkron hata'));
    guest = true;
    expect((await repo(store: broken).finish(GameIds.puzzle, win)).dataOrNull!.signInRequired, isTrue);
    expect((await repo(store: broken).finish(GameIds.puzzle, win.copyWith(success: false))).dataOrNull, const GameScoreResult());
    verifyNever(() => service.finish(any(), any()));
  });

  test('tur yoksa bitiş eskisi gibi', () async {
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 20)));
    final r = await GamesRepositoryImpl(service).finish(GameIds.memory, win);
    expect(r.dataOrNull!.awarded, 20);
  });

  test('Bursa Yapbozu fotoğrafları servisten gelir', () async {
    const photo = PuzzlePhoto(id: 'koza-han', title: 'Koza Han', imageUrl: 'https://example.test/koza.jpg');
    when(() => service.puzzlePhotos()).thenAnswer((_) async => const Success([photo]));
    expect((await repo().puzzlePhotos()).dataOrNull, [photo]);
  });

  group('Günün Turu puanı', () {
    const rules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));

    void claimWith(Future<ApiResult<GameScoreResult>> Function(TourRewardKind kind) answer) => when(
      () => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary')),
    ).thenAnswer((i) => answer(i.positionalArguments.first as TourRewardKind));

    setUp(() {
      when(() => service.tourRules()).thenAnswer((_) async => const Success(rules));
      when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
      claimWith((kind) async => Success(GameScoreResult(awarded: rules.of(kind)!.amount)));
    });

    /// Turun oyunlarını sırayla bitir (tur kaydına doğrudan); [lose] kaybedilir.
    Future<void> play(DailyTourController t, {String? lose}) async {
      for (final s in t.today!.steps) {
        await t.markFinished(s.gameId, win.copyWith(sessionId: s.gameId, success: s.gameId != lose));
      }
    }

    test('üçüncü doğru oyun turu bitirir: kurallar bir kez istenir, günlük puan istenir ve güne yazılır', () async {
      final r = repo();
      await r.finish(GameIds.puzzle, win);
      await r.finish(GameIds.groups, win.copyWith(sessionId: 'groups'));
      await r.claimTourIfDue();
      verifyNever(() => service.tourRules());
      verifyNever(() => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary')));

      await r.finish(GameIds.older, win.copyWith(sessionId: 'older'));
      await r.claimTourIfDue(); // bitişin başlattığı isteği bekler
      verify(() => service.tourRules()).called(1);
      verify(() => service.claimTour(TourRewardKind.daily, key: 'tour-2026-12-17', summary: 'Günün Turu · 3/3')).called(1);
      verifyNever(() => service.claimTour(TourRewardKind.weekly, key: any(named: 'key'), summary: any(named: 'summary')));
      expect((tour.rules, tour.claim.daily, tour.dailyClaimDue), (rules, const GameScoreResult(awarded: 15), false));
      expect((cache.readJson('user.game.tour.2026-12-17')!['claim'] as Map)['daily'], containsPair('awarded', 15));

      await r.claimTourIfDue();
      verifyNever(() => service.tourRules());
      verifyNever(() => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary')));
    });

    test('oyunun sonucu tur puanını beklemez', () async {
      final pending = Completer<ApiResult<GameScoreResult>>();
      claimWith((_) => pending.future);
      when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 100)));
      final r = repo();
      await play(tour);
      // Tur zaten hatasız; son bitiş yine sonucunu hemen döndürür.
      expect((await r.finish(GameIds.older, win)).dataOrNull!.awarded, 100);
      expect(tour.claim.daily, isNull, reason: 'tur puanı yolda');
      pending.complete(const Success(GameScoreResult(awarded: 15)));
      await r.claimTourIfDue();
      expect(tour.claim.daily!.awarded, 15);
    });

    test('bir oyun kaybedilirse tur puanı istenmez', () async {
      await play(tour, lose: GameIds.groups);
      await repo().claimTourIfDue();
      verifyNever(() => service.tourRules());
      verifyNever(() => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary')));
      expect(tour.claim.daily, isNull);
    });

    test('misafir: istek yok, "giriş yap" yalnız bellekte; giriş yapınca puan istenir', () async {
      guest = true;
      final r = repo();
      await play(tour);
      await r.claimTourIfDue();
      verifyNever(() => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary')));
      expect(tour.claim.daily!.signInRequired, isTrue);
      expect(cache.readJson('user.game.tour.2026-12-17'), isNot(contains('claim')));

      guest = false;
      await r.claimTourIfDue();
      verify(() => service.claimTour(TourRewardKind.daily, key: 'tour-2026-12-17', summary: any(named: 'summary'))).called(1);
      expect(tour.claim.daily, const GameScoreResult(awarded: 15));
      verify(() => service.tourRules()).called(1);
    });

    test('ağ hatası yazılmaz, sonraki çağrıda aynı anahtarla yeniden istenir; hak doldu sonucu yazılır', () async {
      claimWith((_) async => const Failure(NetworkException()));
      final r = repo();
      await play(tour);
      await r.claimTourIfDue();
      expect((tour.claim.daily, tour.dailyClaimDue), (null, true));

      claimWith((_) async => const Success(GameScoreResult(alreadyClaimed: true)));
      await r.claimTourIfDue();
      expect(tour.claim.daily!.alreadyClaimed, isTrue);
      verify(() => service.claimTour(TourRewardKind.daily, key: 'tour-2026-12-17', summary: any(named: 'summary'))).called(2);
    });

    test('aynı anda ikinci çağrı yeni istek açmaz, süreni bekler', () async {
      final pending = Completer<ApiResult<GameScoreResult>>();
      claimWith((_) => pending.future);
      final r = repo();
      await play(tour);
      final a = r.claimTourIfDue();
      final b = r.claimTourIfDue();
      expect(identical(a, b), isTrue);
      pending.complete(const Success(GameScoreResult(awarded: 15)));
      await Future.wait([a, b]);
      await r.claimTourIfDue();
      verify(() => service.tourRules()).called(1);
      verify(() => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary'))).called(1);
    });

    test('kurallar alındıysa (kural yok da olsa) yeniden istenmez; kural yoksa puan istenmez', () async {
      when(() => service.tourRules()).thenAnswer((_) async => const Success(TourRewardRules.none));
      final r = repo();
      expect((await r.tourRules()).dataOrNull, TourRewardRules.none);
      await play(tour);
      await r.claimTourIfDue();
      await r.claimTourIfDue();
      verify(() => service.tourRules()).called(1);
      verifyNever(() => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary')));
    });

    test('kurallar alınamazsa puan istenmez, sonraki çağrıda kurallar yeniden istenir', () async {
      when(() => service.tourRules()).thenAnswer((_) async => const Failure(NetworkException()));
      final r = repo();
      await play(tour);
      await r.claimTourIfDue();
      verifyNever(() => service.claimTour(any(), key: any(named: 'key'), summary: any(named: 'summary')));
      when(() => service.tourRules()).thenAnswer((_) async => const Success(rules));
      await r.claimTourIfDue();
      verify(() => service.tourRules()).called(2);
      expect(tour.claim.daily!.awarded, 15);
    });

    test('pazar, 7/7 hatasız: günlük ve haftalık bonus istenir (hafta anahtarı pazartesi)', () async {
      final sunday = DailyTourController(cache, clock: () => DateTime(2026, 12, 20, 21));
      const games = [GameIds.puzzle, GameIds.groups, GameIds.older];
      for (var i = 14; i <= 19; i++) {
        await cache.writeJson(DailyTourController.keyOf(DateTime(2026, 12, i)), {
          'v': 1,
          'games': games,
          'done': {for (final id in games) id: {'success': true}},
        });
      }
      await play(sunday);
      await repo(store: sunday).claimTourIfDue();
      verify(() => service.claimTour(TourRewardKind.daily, key: 'tour-2026-12-20', summary: 'Günün Turu · 3/3')).called(1);
      verify(() => service.claimTour(TourRewardKind.weekly, key: 'tour-week-2026-12-14', summary: 'Haftalık Tur · 7/7')).called(1);
      expect((sunday.claim.daily!.awarded, sunday.claim.weekly!.awarded, sunday.claim.awarded), (15, 95, 110));
      expect(sunday.weeklyClaimDue, isFalse);
    });

    test('tur yoksa hiçbir şey yapmaz; tur kaydı bozuksa hata dışarı çıkmaz', () async {
      await GamesRepositoryImpl(service).claimTourIfDue();
      final broken = _BrokenTour();
      when(() => broken.today).thenThrow(StateError('bozuk'));
      await repo(store: broken).claimTourIfDue();
      verifyNever(() => service.tourRules());
    });
  });

  group('mock servis: yapboz fotoğrafları Nerede Bu? turlarından', () {
    Future<GamesService> mock(Map<String, dynamic> rounds) async {
      final dio = Dio(BaseOptions(baseUrl: 'https://mock.test/api/v1'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) => o.path == '/games/${GameIds.whereIsIt}/rounds'
              ? h.resolve(Response<Object?>(requestOptions: o, statusCode: 200, data: rounds), true)
              : h.reject(DioException(requestOptions: o, type: DioExceptionType.connectionError), true),
        ),
      );
      return GamesService(DioClient(dio: dio, cache: await CacheStore.create()));
    }

    test('tur puanı: sabit kurallar (günlük 15, haftalık 95) ve kuralın tutarı, ağsız', () async {
      final s = await mock(const {});
      expect((await s.tourRules()).dataOrNull, GamesService.mockTourRules);
      expect(GamesService.mockTourRules.daily, const TourRewardRule(amount: 15));
      expect((await s.claimTour(TourRewardKind.daily, key: 'tour-2026-12-17')).dataOrNull, const GameScoreResult(awarded: 15));
      expect((await s.claimTour(TourRewardKind.weekly, key: 'tour-week-2026-12-14')).dataOrNull, const GameScoreResult(awarded: 95));
    });

    test('oyun ayarları: mock ağsız, her oyun açık ve eşikler varsayılan; depo servisinkini döndürür', () async {
      final s = await mock(const {});
      final r = await s.gameSettings();
      expect(r.dataOrNull, GameSettings.none);
      expect(r.dataOrNull!.enabledOf(GameIds.groups), isTrue);
      expect(r.dataOrNull!.thresholdOf(GameIds.dailyWord), 6);
      final closed = GameSettings.of(const [GameSetting(gameId: GameIds.groups, enabled: false)]);
      when(() => service.gameSettings()).thenAnswer((_) async => Success(closed));
      expect((await repo().gameSettings()).dataOrNull, closed);
      when(() => service.gameSettings()).thenAnswer((_) async => Failure(const ServerException(), cached: closed));
      expect((await repo().gameSettings() as Failure<GameSettings>).cached, closed);
    });

    test('mock turlarında görsel yok → boş (oyun uygulamadaki çizimle oynanır)', () async {
      final json = jsonDecode(mockData['assets/mock/games._.rounds.json']!) as Map<String, dynamic>;
      final s = await mock(json);
      expect((await s.whereRounds()).dataOrNull, isNotEmpty);
      expect((await s.puzzlePhotos()).dataOrNull, isEmpty);
    });

    test('görselli tur fotoğraf olur', () async {
      final s = await mock({
        'success': true,
        'data': [
          {'id': 'ulu-cami', 'title': 'Ulu Cami', 'imageUrl': 'https://example.test/ulu.jpg', 'lat': 40.1, 'lng': 29.0},
          {'id': 'yesil', 'title': 'Yeşil', 'imageUrl': '', 'lat': 40.1, 'lng': 29.0},
          {'id': 'koza', 'title': 'Koza Han', 'imageUrl': null, 'lat': 40.1, 'lng': 29.0},
        ],
      });
      final photos = (await s.puzzlePhotos()).dataOrNull!;
      expect([for (final p in photos) (p.id, p.title, p.imageUrl)], [('ulu-cami', 'Ulu Cami', 'https://example.test/ulu.jpg')]);
    });
  });
}
