import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/puzzle/data/puzzle_scenes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/puzzle/view_model/puzzle_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart' show dayNumberOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

void main() {
  late _Repo repo;
  late CacheStore store;
  var now = DateTime(2026, 12, 7, 10);

  const p1 = PuzzlePhoto(id: 'f1', title: 'Koza Han', imageUrl: 'https://x/1.jpg');
  const p2 = PuzzlePhoto(id: 'f2', title: 'Irgandı Köprüsü', imageUrl: 'https://x/2.jpg');

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    repo = _Repo();
    now = DateTime(2026, 12, 7, 10);
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 30)));
    when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([]));
  });

  PuzzleViewModel make({int size = PuzzleViewModel.normalSize, int? threshold}) =>
      PuzzleViewModel(repo, store, size: size, clock: () => now, threshold: threshold);

  String key(String day) => '${PuzzleViewModel.storagePrefixValue}$day';

  /// Yerinde olmayan iki konum.
  (int, int) twoLoose(PuzzleViewModel vm) {
    final loose = [for (var i = 0; i < vm.pieceCount; i++) if (!vm.isPlaced(i)) i];
    return (loose[0], loose[1]);
  }

  /// Bir parçayı yerine oturtan hamle: [target] konumuna ait parça şu an nerede?
  Future<int> placeOne(PuzzleViewModel vm, int target) async {
    final from = vm.order.indexOf(target);
    await vm.swap(from, target);
    return from;
  }

  /// Her konumu sırayla yerine oturtarak çözer; hamle sayısını döndürür.
  Future<int> solve(PuzzleViewModel vm) async {
    var moves = 0;
    for (var pos = 0; pos < vm.pieceCount; pos++) {
      if (vm.isPlaced(pos)) continue;
      now = now.add(const Duration(seconds: 5));
      await placeOne(vm, pos);
      moves++;
    }
    return moves;
  }

  group('karıştırma', () {
    test('her gün ve boyut için aynı; bütün parçalar var, hiçbiri yerinde değil', () {
      for (final size in [2, 3, 4]) {
        for (var day = 0; day < 400; day++) {
          final a = PuzzleViewModel.shuffled(day, size);
          expect(a, PuzzleViewModel.shuffled(day, size), reason: 'gün $day belirlenimci');
          expect([...a]..sort(), List.generate(size * size, (i) => i));
          for (var i = 0; i < a.length; i++) {
            expect(a[i], isNot(i), reason: 'gün $day, $size×$size: $i yerinde başlamış');
          }
        }
      }
    });

    test('günden güne ve boyuttan boyuta değişir', () {
      final days = {for (var d = 0; d < 30; d++) PuzzleViewModel.shuffled(d, 4).join(',')};
      expect(days.length, greaterThan(25));
      expect(PuzzleViewModel.shuffled(5, 3).length, 9);
      expect(PuzzleViewModel.shuffled(5, 4).length, 16);
    });

    test('VM günün karışığıyla açılır: Normal 4×4, Kolay Mod 3×3; hiçbir parça yerinde değil', () {
      final n = dayNumberOf(now);
      final normal = make();
      expect(normal.size, 4);
      expect(normal.pieceCount, 16);
      expect(normal.order, PuzzleViewModel.shuffled(n, 4));
      expect(normal.placedCount, 0);
      expect(normal.solved, isFalse);
      expect(normal.moves, 0);
      expect(normal.scene, PuzzleScene.ofDay(n));

      final easy = make(size: PuzzleViewModel.easySize);
      expect(easy.size, 3);
      expect(easy.order, PuzzleViewModel.shuffled(n, 3));
      expect(easy.placedCount, 0);
    });
  });

  group('dokunma ve sürükleme', () {
    test('ilk dokunuş seçer, aynı parçaya yeniden dokunuş seçimi kaldırır', () {
      final vm = make();
      vm.tap(0);
      expect(vm.selected, 0);
      vm.tap(0);
      expect(vm.selected, isNull);
      expect(vm.moves, 0);
      expect(store.readJson(key(vm.day)), isNull, reason: 'seçim kaydedilmez');
    });

    test('iki dokunuş yer değiştirir, hamle sayılır, seçim kalkar, gün kaydedilir', () async {
      final vm = make();
      final before = vm.order;
      final (a, b) = twoLoose(vm);
      vm
        ..tap(a)
        ..tap(b);
      expect(vm.pieceAt(a), before[b]);
      expect(vm.pieceAt(b), before[a]);
      expect(vm.moves, 1);
      expect(vm.selected, isNull);
      await pumpEventQueue();
      expect(store.readJson(key(vm.day))?['moves'], 1);
    });

    test('sürükleme (swap) dokunmayla aynı; aynı konuma bırakmak ya da geçersiz konum bir şey yapmaz', () async {
      final vm = make();
      final before = vm.order;
      final (a, b) = twoLoose(vm);
      await vm.swap(a, a);
      await vm.swap(a, 99);
      await vm.swap(-1, b);
      vm.tap(99);
      expect(vm.order, before);
      expect(vm.moves, 0);
      expect(vm.selected, isNull);

      await vm.swap(a, b);
      expect(vm.pieceAt(a), before[b]);
      expect(vm.pieceAt(b), before[a]);
      expect(vm.moves, 1);
    });

    test('sürükleme seçimi de kaldırır', () async {
      final vm = make();
      final (a, b) = twoLoose(vm);
      vm.tap(a);
      await vm.swap(b, a);
      expect(vm.selected, isNull);
    });
  });

  test('yerine oturan parça seçilemez, sürüklenemez, üstüne bırakılamaz', () async {
    final vm = make();
    await placeOne(vm, 0);
    expect(vm.isPlaced(0), isTrue);
    expect(vm.placedCount, greaterThanOrEqualTo(1));
    final moves = vm.moves;
    final order = vm.order;
    final loose = [for (var i = 0; i < vm.pieceCount; i++) if (!vm.isPlaced(i)) i].first;

    vm.tap(0);
    expect(vm.selected, isNull);

    await vm.swap(0, loose);
    await vm.swap(loose, 0);
    expect(vm.order, order);

    // Seçili parça yerleşmiş parçaya dokunulunca yer değiştirmez, seçili kalır.
    vm
      ..tap(loose)
      ..tap(0);
    expect(vm.selected, loose);
    expect(vm.order, order);
    expect(vm.moves, moves);
  });

  test('çözünce finish bir kez: güne özgü oturum, success, hamle ve süre; bitmiş gün oynanmaz ve yeniden gönderilmez', () async {
    final vm = make();
    final moves = await solve(vm);
    expect(vm.solved, isTrue);
    expect(vm.finished, isTrue);
    expect(vm.finishedNow, isTrue);
    expect(vm.placedCount, 16);
    expect(vm.moves, moves);
    expect(vm.result?.awarded, 30);

    final f = verify(() => repo.finish(GameIds.puzzle, captureAny())).captured.single as GameFinish;
    expect(f.sessionId, 'puzzle-2026-12-07');
    expect(f.success, isTrue);
    expect(f.moves, moves);
    expect(f.score, moves);
    // İlk hamleden son hamleye: her hamle 5 sn sonra.
    expect(f.durationMs, (moves - 1) * 5000);
    expect(vm.durationMs, (moves - 1) * 5000);
    expect(f.summary, 'Bursa Yapbozu · $moves hamle');

    // Bitmiş günde dokunma ve sürükleme yok sayılır.
    final order = vm.order;
    vm
      ..tap(0)
      ..tap(1);
    await vm.swap(0, 1);
    expect(vm.selected, isNull);
    expect(vm.order, order);
    expect(vm.moves, moves);

    final again = make();
    await again.loadPhoto();
    await pumpEventQueue();
    expect(again.finished, isTrue);
    expect(again.finishedNow, isFalse);
    expect(again.moves, moves);
    expect(again.durationMs, (moves - 1) * 5000);
    expect(again.result?.awarded, 30);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('gönderim yarıda kaldıysa açılışta aynı oturumla yeniden gönderilir', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await solve(vm);
    expect(vm.submitFailed, isTrue);

    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    final again = make();
    await pumpEventQueue();
    expect(again.result?.awarded, 5);
    final calls = verify(() => repo.finish(GameIds.puzzle, captureAny())).captured.cast<GameFinish>();
    expect(calls.map((c) => c.sessionId).toSet(), {'puzzle-2026-12-07'});
  });

  group('geri yükleme', () {
    test('yarıda kalan gün: dizilim, hamle ve geçen süre geri gelir; seçim saklanmaz', () async {
      final vm = make();
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);
      vm.tap(twoLoose(vm).$1);
      final again = make();
      expect(again.order, vm.order);
      expect(again.moves, 1);
      expect(again.selected, isNull);
      expect(again.finished, isFalse);

      // Süre ekran açılınca kaldığı yerden işler.
      now = now.add(const Duration(minutes: 1));
      await solve(again);
      final f = verify(() => repo.finish(GameIds.puzzle, captureAny())).captured.single as GameFinish;
      expect(f.durationMs, greaterThanOrEqualTo(60000));
    });

    test('Kolay Mod gün ortasında değişirse başlanmış oyun kendi boyutuyla sürer', () async {
      final normal = make();
      final (a, b) = twoLoose(normal);
      await normal.swap(a, b);
      final easy = make(size: PuzzleViewModel.easySize);
      expect(easy.size, 4);
      expect(easy.pieceCount, 16);
      expect(easy.order, normal.order);

      // Başlanmamış günde (kayıt yok) yeni tercih geçerli.
      await store.remove(key(normal.day));
      expect(make(size: PuzzleViewModel.easySize).size, 3);
    });

    test('bozuk kayıt yok sayılır, gün baştan başlar', () async {
      final fresh = PuzzleViewModel.shuffled(dayNumberOf(now), 4);
      for (final bad in <Map<String, dynamic>>[
        {'size': 4, 'order': List.generate(9, (i) => i), 'moves': 3},
        {'size': 4, 'order': List.filled(16, 0), 'moves': 3},
        {'size': 4, 'order': [...List.generate(15, (i) => i), 99], 'moves': 3},
        {'size': '4', 'order': List.generate(16, (i) => i), 'moves': 3},
        {'size': 1, 'order': [0], 'moves': 3},
        {'moves': 3},
      ]) {
        await store.writeJson(key('2026-12-07'), bad);
        final vm = make();
        expect(vm.order, fresh, reason: '$bad');
        expect(vm.moves, 0, reason: '$bad');
        expect(vm.finished, isFalse, reason: '$bad');
      }
      verifyNever(() => repo.finish(any(), any()));
    });

    test('fotoğrafla başlanmış gün aynı fotoğrafla sürer, liste yeniden istenmez', () async {
      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([p1, p2]));
      final vm = make();
      await vm.loadPhoto();
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);

      clearInteractions(repo);
      final again = make();
      await again.loadPhoto();
      expect(again.photo?.id, p1.id);
      expect(again.photo?.title, p1.title);
      expect(again.photo?.imageUrl, p1.imageUrl);
      verifyNever(() => repo.puzzlePhotos());
    });

    test('çizimle başlanmış gün çizimle sürer (sonradan fotoğraf gelse de)', () async {
      final vm = make();
      await vm.loadPhoto();
      expect(vm.photo, isNull);
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);

      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([p1]));
      final again = make();
      await again.loadPhoto();
      expect(again.photo, isNull);
      expect(again.scene, vm.scene);
    });
  });

  group('fotoğraf', () {
    test('liste gelince ilk aday; yüklenemezse sıradaki, o da olmazsa çizim', () async {
      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([p1, p2]));
      final vm = make();
      expect(vm.photo, isNull);
      await vm.loadPhoto();
      expect(vm.loadingPhoto, isFalse);
      expect(vm.photo, same(p1));
      vm.photoFailed(p1);
      expect(vm.photo, same(p2));
      // Eski fotoğrafın geç gelen hatası yok sayılır.
      vm.photoFailed(p1);
      expect(vm.photo, same(p2));
      vm.photoFailed(p2);
      expect(vm.photo, isNull);
      expect(vm.photoError, isFalse);
    });

    test('aynı adres iki kez denenmez', () async {
      const dup = PuzzlePhoto(id: 'f1b', title: 'Koza Han 2', imageUrl: 'https://x/1.jpg');
      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([p1, dup, p2]));
      final vm = make();
      await vm.loadPhoto();
      vm.photoFailed(p1);
      expect(vm.photo, same(p2));
    });

    test('liste boş ya da hata → çizim', () async {
      final vm = make();
      await vm.loadPhoto();
      expect(vm.photo, isNull);

      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Failure(NetworkException()));
      final failed = make();
      await failed.loadPhoto();
      expect(failed.photo, isNull);
      expect(failed.loadingPhoto, isFalse);
    });

    test('liste beklenirken parçalar oynanmaz', () async {
      final answer = Completer<ApiResult<List<PuzzlePhoto>>>();
      when(() => repo.puzzlePhotos()).thenAnswer((_) => answer.future);
      final vm = make();
      final loading = vm.loadPhoto();
      expect(vm.loadingPhoto, isTrue);
      final (a, b) = twoLoose(vm);
      vm.tap(a);
      await vm.swap(a, b);
      expect(vm.selected, isNull);
      expect(vm.moves, 0);

      answer.complete(const Success([p1]));
      await loading;
      expect(vm.loadingPhoto, isFalse);
      expect(vm.photo, same(p1));
      vm.tap(a);
      expect(vm.selected, a);
    });

    test('ilk hamleden sonra resim değişmez: yükleme hatası "Tekrar dene" açar', () async {
      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([p1, p2]));
      final vm = make();
      await vm.loadPhoto();
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);

      // Yeniden yükleme isteği resmi değiştirmez.
      await vm.loadPhoto();
      expect(vm.photo, same(p1));

      vm.photoFailed(p1);
      expect(vm.photo, same(p1));
      expect(vm.photoError, isTrue);
      // Hata açıkken parçalar oynanmaz.
      final order = vm.order;
      vm.tap(twoLoose(vm).$1);
      expect(vm.selected, isNull);
      expect(vm.order, order);

      final attempt = vm.photoAttempt;
      vm.retryPhoto();
      expect(vm.photoError, isFalse);
      expect(vm.photoAttempt, attempt + 1);
      expect(vm.photo, same(p1));
    });
  });

  group('gün değişimi', () {
    test('aynı gün checkDay bir şey değiştirmez; gece yarısı geçince yeni karışık, kayıt temizlenir, fotoğraf yeniden istenir', () async {
      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([p1]));
      final vm = make();
      await vm.loadPhoto();
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);
      vm.checkDay();
      expect(vm.moves, 1);
      verify(() => repo.puzzlePhotos()).called(1);

      now = DateTime(2026, 12, 8, 0, 0, 1);
      when(() => repo.puzzlePhotos()).thenAnswer((_) async => const Success([p2]));
      vm.checkDay();
      expect(vm.day, '2026-12-08');
      expect(vm.moves, 0);
      expect(vm.selected, isNull);
      expect(vm.finished, isFalse);
      expect(vm.order, PuzzleViewModel.shuffled(dayNumberOf(now), 4));
      expect(vm.placedCount, 0);
      expect(vm.scene, PuzzleScene.ofDay(dayNumberOf(now)));
      expect(vm.nextPuzzleAt, DateTime(2026, 12, 9));
      await pumpEventQueue();
      verify(() => repo.puzzlePhotos()).called(1);
      expect(vm.photo, same(p2));
      expect(store.readJson(key('2026-12-07')), isNull);
    });

    test('bitmiş günün ertesi günü yeniden oynanır', () async {
      final vm = make();
      await solve(vm);
      expect(vm.finished, isTrue);
      now = DateTime(2026, 12, 8, 9);
      vm.checkDay();
      expect(vm.finished, isFalse);
      expect(vm.finishedNow, isFalse);
      expect(vm.result, isNull);
      // Yeni günün fotoğraf listesi beklenir, sonra oynanır.
      expect(vm.loadingPhoto, isTrue);
      await pumpEventQueue();
      vm.tap(twoLoose(vm).$1);
      expect(vm.selected, isNotNull);
    });
  });

  group('süre (yalnız ekran açıkken)', () {
    test('ilk hamleyle başlar; arka planda durur, dönünce kaldığı yerden işler', () async {
      final vm = make();
      now = now.add(const Duration(minutes: 2)); // hamle yokken süre yok
      expect(vm.elapsed, Duration.zero);
      expect(vm.timing, isFalse);
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);
      expect(vm.timing, isTrue);
      now = now.add(const Duration(seconds: 30));
      vm.pauseClock();
      now = now.add(const Duration(minutes: 10));
      expect(vm.elapsed, const Duration(seconds: 30));
      expect(store.readJson(key(vm.day))?['elapsedMs'], 30000);
      vm.resumeClock();
      now = now.add(const Duration(seconds: 5));
      expect(vm.elapsed, const Duration(seconds: 35));
    });

    test('ekran kapalıyken süre işlemez: kapanışta kaydedilir, açılınca kaldığı yerden', () async {
      final vm = make();
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);
      now = now.add(const Duration(seconds: 40));
      vm.dispose();
      now = now.add(const Duration(hours: 3));
      final again = make();
      expect(again.elapsed, const Duration(seconds: 40));
      now = now.add(const Duration(seconds: 20));
      expect(again.elapsed, const Duration(minutes: 1));
    });

    test('çözülünce süre sabitlenir; duraklatma / devam bir şey değiştirmez', () async {
      final vm = make();
      await solve(vm);
      final d = vm.elapsed;
      now = now.add(const Duration(minutes: 5));
      vm
        ..pauseClock()
        ..resumeClock();
      expect(vm.elapsed, d);
      expect(vm.timing, isFalse);
    });
  });

  group('"doğru" şartı (en çok saniye)', () {
    /// İlk hamleden [d] sonra kalan parçaları aynı anda yerine oturtur.
    Future<GameFinish> solveIn(PuzzleViewModel vm, Duration d) async {
      clearInteractions(repo);
      await placeOne(vm, _firstLoose(vm)); // süre başlar
      now = now.add(d);
      for (var pos = 0; pos < vm.pieceCount; pos++) {
        if (!vm.isPlaced(pos)) await placeOne(vm, pos);
      }
      expect(vm.solved, isTrue);
      return verify(() => repo.finish(GameIds.puzzle, captureAny())).captured.single as GameFinish;
    }

    test('eşik sınırı: süre eşiğe eşitse doğru, bir saniye fazlası kaçtı', () async {
      final ok = await solveIn(make(threshold: 60), const Duration(seconds: 60, milliseconds: 900));
      expect(ok.success, isTrue, reason: 'ekrandaki gibi tam saniye: 1:00');

      SharedPreferences.setMockInitialValues({});
      store = await CacheStore.create();
      final vm = make(threshold: 60);
      final late = await solveIn(vm, const Duration(seconds: 61));
      expect(late.success, isFalse);
      expect(vm.success, isFalse);
      expect(vm.finished, isTrue, reason: 'yapboz yine biter');
      expect(late.contentKey, isNull);
    });

    test('eşik 0: süre şartı yok, her süre doğru', () async {
      final vm = make(threshold: 0);
      expect(vm.hasTimeLimit, isFalse);
      final f = await solveIn(vm, const Duration(hours: 2));
      expect(f.success, isTrue);
    });

    test('oynarken şart geçilince overTime; varsayılan 300 sn, sınır dışı değer kırpılır', () async {
      final vm = make();
      expect(vm.threshold, 300);
      final (a, b) = twoLoose(vm);
      await vm.swap(a, b);
      now = now.add(const Duration(seconds: 300));
      expect(vm.overTime, isFalse);
      now = now.add(const Duration(seconds: 1));
      expect(vm.overTime, isTrue);
      expect(make(threshold: 5000).threshold, 1800);
      expect(make(threshold: -1).threshold, 0);
    });

    test('biten gün o günkü şartla açılır (panel sonradan değişse de)', () async {
      final vm = make(threshold: 600);
      await solveIn(vm, const Duration(seconds: 400));
      expect(vm.success, isTrue);
      final again = make(threshold: 60);
      expect(again.finished, isTrue);
      expect(again.threshold, 600);
      expect(again.success, isTrue);
    });
  });
}

/// Yerinde olmayan ilk konum.
int _firstLoose(PuzzleViewModel vm) {
  for (var i = 0; i < vm.pieceCount; i++) {
    if (!vm.isPlaced(i)) return i;
  }
  return 0;
}
