import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/mock_data.g.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/games_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Service extends Mock implements GamesService {}

class _BrokenDay extends Mock implements GameDayController {}

/// Oyun bitişi: günlük bulmaca sonuç ne olursa olsun (kazandı, kaybetti, misafir, sunucu hatası) bugün oynandı yazılır;
/// puan yalnız hedefe ulaşınca istenir, alınınca güne yazılır.
void main() {
  late _Service service;
  late CacheStore cache;
  late GameDayController day;
  var guest = false;
  const win = GameFinish(sessionId: 'puzzle-2026-12-30', durationMs: 1000, moves: 12, summary: 'Bursa Yapbozu · 12 hamle');

  setUpAll(() => registerFallbackValue(win));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = _Service();
    cache = await CacheStore.create();
    day = GameDayController(cache, clock: () => DateTime(2026, 12, 30, 10));
    guest = false;
  });

  GamesRepositoryImpl repo({GameDayController? store}) => GamesRepositoryImpl(service, isGuest: () => guest, day: store ?? day);

  test('hedefe ulaşan oyun: sonuç sunucuya gider, puan bugün için alındı yazılır', () async {
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    expect((await repo().finish(GameIds.puzzle, win)).dataOrNull, const GameScoreResult(awarded: 5));
    expect((day.playedToday(GameIds.puzzle), day.claimedToday(GameIds.puzzle)), (true, true));
    verify(() => service.finish(GameIds.puzzle, win)).called(1);
  });

  test('sunucu "bugün alındı" ya da "onayda" derse de alındı yazılır; puansız oyunda yazılmaz', () async {
    when(() => service.finish(GameIds.memory, any())).thenAnswer((_) async => const Success(GameScoreResult(alreadyClaimed: true)));
    when(() => service.finish(GameIds.chess, any())).thenAnswer((_) async => const Success(GameScoreResult(pending: true)));
    when(() => service.finish(GameIds.merge2048, any())).thenAnswer((_) async => const Success(GameScoreResult()));
    for (final id in [GameIds.memory, GameIds.chess, GameIds.merge2048]) {
      await repo().finish(id, win);
    }
    expect([GameIds.memory, GameIds.chess, GameIds.merge2048].map(day.claimedToday), [true, true, false]);
    expect(day.playedToday(GameIds.memory), isFalse, reason: 'sınırsız oyun "bugün oynandı" sayılmaz');
  });

  test('kaybedilen oyun: bugün oynandı yazılır, puan istenmez', () async {
    expect((await repo().finish(GameIds.groups, win.copyWith(success: false))).dataOrNull, const GameScoreResult());
    expect((day.playedToday(GameIds.groups), day.claimedToday(GameIds.groups)), (true, false));
    verifyNever(() => service.finish(any(), any()));
  });

  test('daha önceki bir günde çözülen bulmaca: puan istenmez, "tekrar" döner', () async {
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    final solved = win.copyWith(contentKey: 'koza-han');
    final yesterday = GameDayController(cache, clock: () => DateTime(2026, 12, 29, 10));
    expect((await repo(store: yesterday).finish(GameIds.puzzle, solved)).dataOrNull!.awarded, 5);
    expect((await repo().finish(GameIds.puzzle, solved)).dataOrNull, const GameScoreResult(repeat: true));
    verify(() => service.finish(any(), any())).called(1);
    expect(day.claimedToday(GameIds.puzzle), isFalse);
  });

  test('misafir: bugün oynandı yazılır, istek yok, giriş gerekli', () async {
    guest = true;
    expect((await repo().finish(GameIds.older, win)).dataOrNull!.signInRequired, isTrue);
    expect((day.playedToday(GameIds.older), day.claimedToday(GameIds.older)), (true, false));
    verifyNever(() => service.finish(any(), any()));
  });

  test('sunucu hatası: hata yeniden denensin diye döner, puan alındı yazılmaz; yeniden gönderim alır', () async {
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    expect(await repo().finish(GameIds.puzzle, win), isA<Failure<GameScoreResult>>());
    expect((day.playedToday(GameIds.puzzle), day.claimedToday(GameIds.puzzle)), (true, false));
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    expect((await repo().finish(GameIds.puzzle, win)).dataOrNull!.awarded, 5);
    expect(day.claimedToday(GameIds.puzzle), isTrue);
    verify(() => service.finish(GameIds.puzzle, any())).called(2);
  });

  test('günlük kayıt yazılamazsa oyunun sonucu yine gönderilir', () async {
    final broken = _BrokenDay();
    when(() => broken.markFinished(any(), any())).thenAnswer((_) async => throw StateError('disk dolu'));
    when(() => broken.markClaimed(any())).thenThrow(StateError('senkron hata'));
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    expect((await repo(store: broken).finish(GameIds.whereIsIt, win)).dataOrNull!.awarded, 5);
    verify(() => broken.markFinished(GameIds.whereIsIt, win)).called(1);
  });

  test('günlük kayıt yazılamazsa misafirde de giriş istenir, kayıpta puan istenmez', () async {
    final broken = _BrokenDay();
    when(() => broken.markFinished(any(), any())).thenThrow(StateError('senkron hata'));
    guest = true;
    expect((await repo(store: broken).finish(GameIds.puzzle, win)).dataOrNull!.signInRequired, isTrue);
    expect((await repo(store: broken).finish(GameIds.puzzle, win.copyWith(success: false))).dataOrNull, const GameScoreResult());
    verifyNever(() => service.finish(any(), any()));
  });

  test('günlük kayıt yoksa sonuç yine gönderilir', () async {
    when(() => service.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    expect((await GamesRepositoryImpl(service).finish(GameIds.memory, win)).dataOrNull!.awarded, 5);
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
