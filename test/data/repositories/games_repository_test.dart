import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/mock_data.g.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/games_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Service extends Mock implements GamesService {}

class _BrokenTour extends Mock implements DailyTourController {}

/// Oyun bitişi: sonuç ne olursa olsun (kazandı, kaybetti, misafir, sunucu hatası) Günün Turu'nda adım biter.
void main() {
  late _Service service;
  late DailyTourController tour;
  var guest = false;
  // 17 Aralık 2026'nın turu (8 oyunluk havuz, 350*3 % 8 = 2): Bursa Yapbozu, Dörtlü Bul, Hangisi Daha Eski?
  const win = GameFinish(sessionId: 'puzzle-2026-12-17', durationMs: 1000, moves: 12, summary: 'Bursa Yapbozu · 12 hamle');

  setUpAll(() => registerFallbackValue(win));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = _Service();
    tour = DailyTourController(await CacheStore.create(), clock: () => DateTime(2026, 12, 17, 10));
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
