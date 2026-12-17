import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/view_model/where_game_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

const _rounds = [
  WhereRound(id: 'r1', title: 'Ulu Cami', lat: 40.1840, lng: 29.0620),
  WhereRound(id: 'r2', title: 'Teleferik', lat: 40.1950, lng: 29.0900, hint: 'Uludağ eteği'),
  WhereRound(id: 'r3', title: 'Koza Han', lat: 40.1835, lng: 29.0630),
];

void main() {
  late _Repo repo;
  late CacheStore store;
  var now = DateTime(2026, 12, 7, 10);

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    repo = _Repo();
    now = DateTime(2026, 12, 7, 10);
  });

  WhereGameViewModel make({bool persist = true, int? threshold}) =>
      WhereGameViewModel(repo, store: persist ? store : null, random: math.Random(1), clock: () => now, threshold: threshold);

  /// Turu oynar: [offset] derece kuzeye kayık iğne.
  Future<void> play(WhereGameViewModel vm, {double offset = 0}) async {
    final r = vm.current!;
    vm.placeGuess(LatLng(r.lat + offset, r.lng));
    vm.confirm();
    await vm.next();
  }

  test('yükle → iğne → onay → sonraki → bitiş; finish bir kez', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    final vm = make();
    await vm.load();
    expect(vm.state, isA<ViewSuccess<List<WhereRound>>>());
    expect(vm.roundCount, 3);
    expect(vm.index, 0);
    expect(vm.canConfirm, isFalse, reason: 'iğne yokken onay yok');

    vm.confirm();
    expect(vm.revealed, isFalse);

    // İğne düşer, taşınır; onaydan sonra taşınmaz.
    vm.placeGuess(const LatLng(40.0, 29.0));
    vm.placeGuess(const LatLng(40.1840, 29.0620));
    expect(vm.guess, const LatLng(40.1840, 29.0620));
    now = now.add(const Duration(seconds: 20));
    vm.confirm();
    expect(vm.revealed, isTrue);
    expect(vm.currentResult!.meters, 0);
    expect(vm.currentResult!.score, 1000);
    vm.placeGuess(const LatLng(40.0, 29.0));
    expect(vm.guess, const LatLng(40.1840, 29.0620));

    await vm.next();
    expect(vm.index, 1);
    expect(vm.guess, isNull);
    expect(vm.revealed, isFalse);

    await play(vm, offset: .1); // ~11 km → 0
    expect(vm.results[1].score, 0);
    expect(vm.isLastRound, isTrue);
    await play(vm, offset: .0135); // ~1,5 km
    expect(vm.finished, isTrue);
    expect(vm.results, hasLength(3));
    final third = vm.results[2].score;
    expect(third, inExclusiveRange(700, 760));

    final captured = verify(() => repo.finish(captureAny(), captureAny())).captured;
    expect(captured, hasLength(2), reason: 'tek gönderim');
    expect(captured[0], GameIds.whereIsIt);
    final f = captured[1] as GameFinish;
    expect(f.moves, 3);
    expect(f.score, 1000 + third);
    expect(f.success, isTrue);
    expect(f.durationMs, 20000);
    expect(f.sessionId, startsWith('where-'));
    expect(f.summary, startsWith('Nerede Bu? · 1.'));
    expect(f.contentKey, 'r1|r2|r3');
    expect(vm.result!.awarded, 50);

    // Bitişten sonra next/retry yeniden göndermez.
    await vm.next();
    await vm.retrySubmit();
    verifyNever(() => repo.finish(any(), any()));
  });

  test('başarısız oyun success:false ile bildirilir; tekrar oyna yeni oturum açar', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    final vm = make();
    await vm.load();
    final firstSession = vm.sessionId;
    for (var i = 0; i < 3; i++) {
      await play(vm, offset: .2);
    }
    expect(vm.total, 0);
    expect(vm.success, isFalse);
    final f = verify(() => repo.finish(any(), captureAny())).captured.single as GameFinish;
    expect(f.success, isFalse);
    expect(f.summary, 'Nerede Bu? · 0 puan');

    vm.restart();
    expect(vm.finished, isFalse);
    expect(vm.index, 0);
    expect(vm.results, isEmpty);
    expect(vm.sessionId, isNot(firstSession));
  });

  group('panelin şartı (en çok puanın yüzdesi)', () {
    setUp(() {
      when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    });

    /// İki tam isabet (2 × 1000) ve bir puansız tur (≥5 km): toplam tam 2000.
    Future<WhereGameViewModel> playTwoThousand(int? threshold) async {
      final vm = make(threshold: threshold);
      await vm.load();
      await play(vm);
      await play(vm, offset: .2);
      await play(vm);
      expect(vm.total, 2000);
      return vm;
    }

    test('varsayılan %50: hedef 1.500', () async {
      final vm = make();
      await vm.load();
      expect(vm.threshold, 50);
      expect(vm.goal, 1500);
    });

    for (final (threshold, goal, success) in [(66, 1980, true), (67, 2010, false), (100, 3000, false), (10, 300, true)]) {
      test('%$threshold → hedef $goal, 2000 puan → success: $success', () async {
        final vm = await playTwoThousand(threshold);
        expect(vm.goal, goal);
        expect(vm.success, success);
        final f = verify(() => repo.finish(GameIds.whereIsIt, captureAny())).captured.single as GameFinish;
        expect(f.success, success);
        expect(f.score, 2000);
      });
    }

    test('sınır dışı şart kırpılır: 0 → %10, 250 → %100', () {
      expect(make(threshold: 0).threshold, 10);
      expect(make(threshold: 250).threshold, 100);
      expect(make().threshold, GameThreshold.defaults[GameIds.whereIsIt]!.defaultValue);
    });
  });

  group('tekrar anahtarı (contentKey)', () {
    test('günün yerlerinin kimlikleri sıralı, | ile; sıra fark etmez', () {
      expect(WhereGameViewModel.contentKeyOf(_rounds), 'r1|r2|r3');
      expect(WhereGameViewModel.contentKeyOf(_rounds.reversed.toList()), 'r1|r2|r3');
      expect(WhereGameViewModel.contentKeyOf(const []), isNull);
    });

    test('kimliği olmayan yer ad ve konumla tanınır', () {
      const r = WhereRound(id: '', title: 'Koza Han', lat: 40.18, lng: 29.06);
      expect(WhereGameViewModel.contentKeyOf(const [r, WhereRound(id: 'a1', title: 'x', lat: 0, lng: 0)]), 'Koza Han@40.18,29.06|a1');
    });

    test('yüklenmeden null; yüklenince günün turları', () async {
      when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
      final vm = make();
      expect(vm.contentKey, isNull);
      await vm.load();
      expect(vm.contentKey, 'r1|r2|r3');
    });
  });

  group('günlük turlar: cevabı görülen turlar bugün pratik', () {
    setUp(() {
      when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    });

    test('günün ilk oyunu puanlı; kaybedip tekrar oynamak pratik, puan istenmez', () async {
      final vm = make();
      await vm.load();
      expect(vm.practice, isFalse, reason: 'günün ilk denemesi puanlı');
      expect(vm.restartIsPractice, isFalse);

      // ~900/3000: kaybeder ama üç yerin iğnesini ve adını görür.
      for (var i = 0; i < 3; i++) {
        await play(vm, offset: .032);
      }
      expect(vm.total, inInclusiveRange(800, 1000));
      expect(vm.success, isFalse);
      final first = verify(() => repo.finish(GameIds.whereIsIt, captureAny())).captured.single as GameFinish;
      expect(first.success, isFalse);
      expect(vm.restartIsPractice, isTrue);

      vm.restart();
      expect(vm.practice, isTrue);
      expect(vm.finished, isFalse);
      for (var i = 0; i < 3; i++) {
        await play(vm);
      }
      expect(vm.finished, isTrue);
      expect(vm.total, 3000);
      expect(vm.success, isTrue);
      expect(vm.submitting, isFalse);
      expect(vm.submitFailed, isFalse, reason: 'pratikte "yeniden gönder" yok');
      expect(vm.result, isNull);
      await vm.retrySubmit();
      verifyNever(() => repo.finish(any(), any()));
    });

    test('bellek içi (depo yok) de tekrar oyna pratik', () async {
      final vm = make(persist: false);
      await vm.load();
      await play(vm, offset: .2);
      vm.restart();
      expect(vm.practice, isTrue);
    });

    test('aynı gün yeni ekran: tek tur açılıp çıkılmış olsa da pratik', () async {
      final a = make();
      await a.load();
      final r = a.current!;
      a
        ..placeGuess(LatLng(r.lat, r.lng))
        ..confirm()
        ..dispose();
      await pumpEventQueue();
      expect(store.readJson('${WhereGameViewModel.storagePrefix}2026-12-07')?['ids'], ['r1']);

      now = DateTime(2026, 12, 7, 22);
      final b = make();
      await b.load();
      expect(b.practice, isTrue);
      for (var i = 0; i < 3; i++) {
        await play(b);
      }
      expect(b.finished, isTrue);
      expect(b.result, isNull);
      verifyNever(() => repo.finish(any(), any()));
    });

    test('bugün görülen başka turlar bu turları pratik yapmaz', () async {
      await store.writeJson('${WhereGameViewModel.storagePrefix}2026-12-07', {
        'v': 1,
        'ids': ['x9'],
      });
      final vm = make();
      await vm.load();
      expect(vm.practice, isFalse);
    });

    test('ertesi gün yeniden puanlı; dünkü kayıt silinir', () async {
      final a = make();
      await a.load();
      for (var i = 0; i < 3; i++) {
        await play(a, offset: .2);
      }
      a.dispose();
      clearInteractions(repo);

      now = DateTime(2026, 12, 8, 9);
      final b = make();
      await b.load();
      expect(b.practice, isFalse);
      await pumpEventQueue();
      expect(store.readJson('${WhereGameViewModel.storagePrefix}2026-12-07'), isNull);
      for (var i = 0; i < 3; i++) {
        await play(b);
      }
      final f = verify(() => repo.finish(GameIds.whereIsIt, captureAny())).captured.single as GameFinish;
      expect(f.success, isTrue);
      expect(f.score, 3000);
      expect(b.result!.awarded, 50);
    });

    test('gece yarısı geçince tekrar oyna yeni günün turlarını yükler ve puanlıdır', () async {
      now = DateTime(2026, 12, 7, 23, 58);
      final vm = make();
      await vm.load();
      for (var i = 0; i < 3; i++) {
        await play(vm, offset: .2);
      }
      now = DateTime(2026, 12, 8, 0, 1);
      expect(vm.restartIsPractice, isFalse);
      vm.restart();
      await pumpEventQueue();
      verify(() => repo.whereRounds()).called(2);
      expect(vm.practice, isFalse);
      expect(vm.finished, isFalse);
      expect(vm.index, 0);
    });
  });

  test('boş tur → boş durum', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(<WhereRound>[]));
    final vm = make();
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<WhereRound>>>());
    expect(vm.current, isNull);
    vm.placeGuess(const LatLng(40, 29));
    expect(vm.guess, isNull);
  });

  test('tur yükleme hatası → hata; yeniden dene yükler', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.load();
    expect(vm.state, isA<ViewError<List<WhereRound>>>());
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    await vm.load();
    expect(vm.current!.id, 'r1');
  });

  test('gönderim hatası → yeniden dene aynı oturumla', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.load();
    for (var i = 0; i < 3; i++) {
      await play(vm);
    }
    expect(vm.submitFailed, isTrue);
    expect(vm.result, isNull);

    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    await vm.retrySubmit();
    expect(vm.submitFailed, isFalse);
    expect(vm.result!.awarded, 50);
    final calls = verify(() => repo.finish(any(), captureAny())).captured.cast<GameFinish>();
    expect(calls, hasLength(2));
    expect(calls[0].sessionId, calls[1].sessionId);
    expect(calls[1].score, 3000);
  });

  test('ipucu tur başına kapanır', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    final vm = make();
    await vm.load();
    vm.showHint();
    expect(vm.hintOpen, isTrue);
    await play(vm);
    expect(vm.hintOpen, isFalse);
  });

  test('sonuç özeti: turların günü, yeni yerlerin saati, en yakın / ortalama uzaklık, paylaşım ızgarası', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    final vm = make();
    expect(vm.day, '');
    expect(vm.nextRoundsAt, isNull);
    expect(vm.closestMeters, isNull);
    await vm.load();
    expect(vm.day, '2026-12-07');
    expect(vm.nextRoundsAt, DateTime(2026, 12, 8));
    expect(vm.now, now);

    await play(vm); // 0 m → 1000
    await play(vm, offset: .1); // ~11 km → 0
    await play(vm, offset: .0135); // ~1,5 km → ~730
    final m = [for (final r in vm.results) r.meters];
    expect(vm.closestMeters, 0);
    expect(vm.averageMeters, ((m[0] + m[1] + m[2]) / 3).round());
    expect(vm.shareGrid, '🟩⬜🟨');
  });
}
