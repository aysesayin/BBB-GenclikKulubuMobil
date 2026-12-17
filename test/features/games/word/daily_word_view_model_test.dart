import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/view_model/daily_word_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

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
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 20)));
  });

  DailyWordViewModel make({int max = 6}) =>
      DailyWordViewModel(repo, store, maxGuesses: max, clock: () => now, answers: const ['KUBBE']);

  Future<void> guess(DailyWordViewModel vm, String word) async {
    for (final ch in word.split('')) {
      vm.type(ch);
    }
    await vm.enter();
  }

  GameFinish lastFinish() => verify(() => repo.finish(GameIds.dailyWord, captureAny())).captured.last as GameFinish;

  test('harf girişi: Türkçe büyük harf, yabancı harf yok, 5 harf sınırı, sil', () {
    final vm = make();
    vm
      ..type('i')
      ..type('ı')
      ..type('q')
      ..type('w')
      ..type('ş')
      ..type('1');
    expect(vm.current, 'İIŞ');
    vm
      ..type('a')
      ..type('b')
      ..type('c');
    expect(vm.current, 'İIŞAB');
    vm.backspace();
    expect(vm.current, 'İIŞA');
  });

  test('eksik harfte uyarı, gönderim yok; yeni harf uyarıyı kaldırır', () async {
    final vm = make();
    vm
      ..type('K')
      ..type('U');
    expect(await vm.enter(), isFalse);
    expect(vm.notice, WordNotice.tooShort);
    expect(vm.guesses, isEmpty);
    vm.type('B');
    expect(vm.notice, isNull);
  });

  test('kazanma → finish bir kez, güne özgü oturum; sonuç kaydedilir, yeniden açınca gönderilmez', () async {
    final vm = make();
    await guess(vm, 'BEBEK');
    expect(vm.status, WordStatus.playing);
    expect(vm.guessesLeft, 5);
    verifyNever(() => repo.finish(any(), any()));
    now = now.add(const Duration(minutes: 2));
    await guess(vm, 'kubbe');
    expect(vm.status, WordStatus.won);
    expect(vm.finishedNow, isTrue);
    expect(vm.result?.awarded, 20);
    final f = lastFinish();
    expect(f.sessionId, 'word-2026-12-07');
    expect(f.success, isTrue);
    expect(f.moves, 2);
    expect(f.score, 2);
    expect(f.durationMs, greaterThan(0));
    expect(f.summary, 'Günün Kelimesi · 2/6');

    // Bitmiş günde girdi yok sayılır.
    vm.type('A');
    expect(vm.current, isEmpty);

    final again = make();
    await pumpEventQueue();
    expect(again.status, WordStatus.won);
    expect(again.finishedNow, isFalse);
    expect(again.guesses, ['BEBEK', 'KUBBE']);
    expect(again.result?.awarded, 20);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('kaybetme → finish success:false, skor X/6', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    final vm = make();
    for (var i = 0; i < 6; i++) {
      await guess(vm, 'HAMAM');
    }
    expect(vm.status, WordStatus.lost);
    expect(vm.scoreText, 'X/6');
    final f = lastFinish();
    expect(f.success, isFalse);
    expect(f.moves, 6);
    expect(f.summary, 'Günün Kelimesi · X/6');
    expect(await vm.enter(), isFalse);
  });

  test('Kolay Mod 8 hak; başlamış oyun kaydedildiği hak sayısıyla sürer', () async {
    final easy = make(max: 8);
    expect(easy.maxGuesses, 8);
    await guess(easy, 'HAMAM');
    final normal = make();
    expect(normal.maxGuesses, 8);
    expect(normal.guesses, ['HAMAM']);
    expect(normal.status, WordStatus.playing);
  });

  test('yarıda kalan gün geri yüklenir; yazılmakta olan satır saklanmaz', () async {
    final vm = make();
    await guess(vm, 'BEBEK');
    vm.type('K');
    final again = make();
    expect(again.guesses, ['BEBEK']);
    expect(again.current, isEmpty);
    expect(again.status, WordStatus.playing);
    expect(store.readJson('${DailyWordViewModel.storagePrefix}2026-12-07'), isNotNull);
  });

  test('gönderim hatası → yeniden dene aynı oturum kimliğiyle', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await guess(vm, 'KUBBE');
    expect(vm.submitFailed, isTrue);
    expect(vm.result, isNull);

    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(pending: true)));
    await vm.retrySubmit();
    expect(vm.submitFailed, isFalse);
    expect(vm.result?.pending, isTrue);
    final calls = verify(() => repo.finish(GameIds.dailyWord, captureAny())).captured.cast<GameFinish>();
    expect(calls, hasLength(2));
    expect(calls.map((c) => c.sessionId).toSet(), {'word-2026-12-07'});

    // Sonuç kaydedildi: yeniden açınca gönderilmez.
    final again = make();
    await pumpEventQueue();
    expect(again.result?.pending, isTrue);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('bitmiş ama sonucu alınamamış gün açılışta kendiliğinden gönderilir', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    await guess(make(), 'KUBBE');
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 5)));
    final again = make();
    await pumpEventQueue();
    expect(again.result?.awarded, 5);
    expect(lastFinish().sessionId, 'word-2026-12-07');
  });

  test('klavye durumları en iyi bilgiyi tutar; paylaşım ızgarası harf içermez', () async {
    final vm = make();
    await guess(vm, 'BEBEK');
    await guess(vm, 'KUBBE');
    final keys = vm.keyStates;
    expect(keys['B'], LetterState.hit);
    expect(keys['K'], LetterState.hit);
    expect(keys['E'], LetterState.hit);
    expect(vm.shareGrid, '🟨🟨🟩⬛🟨\n🟩🟩🟩🟩🟩');
    expect(RegExp('[A-ZÇĞİÖŞÜ]').hasMatch(vm.shareGrid), isFalse);
  });

  test('gece yarısı geçince yeni güne geçer', () async {
    final vm = make();
    await guess(vm, 'BEBEK');
    vm.checkDay();
    expect(vm.guesses, hasLength(1));
    now = DateTime(2026, 12, 8, 0, 0, 1);
    vm.checkDay();
    expect(vm.day, '2026-12-08');
    expect(vm.guesses, isEmpty);
    expect(vm.nextWordTime, DateTime(2026, 12, 9));
    // Önceki günün kaydı temizlenir.
    expect(store.readJson('${DailyWordViewModel.storagePrefix}2026-12-07'), isNull);
  });

  test('geri sayım kayıtlı günden: gece yarısı sıfıra iner, ekran denetimi yeni güne geçirir', () async {
    now = DateTime(2026, 12, 7, 23, 59, 59);
    final vm = make();
    await guess(vm, 'KUBBE');
    expect(vm.nextWordTime.difference(vm.now), const Duration(seconds: 1));
    // Gece yarısı geçti, henüz checkDay çağrılmadı: ekrandaki koşul (!now.isBefore(nextWordTime)) tutmalı.
    now = DateTime(2026, 12, 8, 0, 0, 1);
    expect(vm.now.isBefore(vm.nextWordTime), isFalse);
    vm.checkDay();
    expect(vm.day, '2026-12-08');
    expect(vm.status, WordStatus.playing);
  });

  test('gönderim sürerken gece yarısı geçerse dünün sonucu bugüne yazılmaz', () async {
    now = DateTime(2026, 12, 7, 23, 59, 58);
    final answer = Completer<ApiResult<GameScoreResult>>();
    when(() => repo.finish(any(), any())).thenAnswer((_) => answer.future);
    final vm = make();
    final played = guess(vm, 'KUBBE');
    await pumpEventQueue();
    expect(vm.submitting, isTrue);

    now = DateTime(2026, 12, 8, 0, 0, 1);
    vm.checkDay();
    expect((vm.day, vm.status, vm.submitting), ('2026-12-08', WordStatus.playing, false));

    answer.complete(const Success(GameScoreResult(awarded: 20)));
    await played;
    expect(vm.result, isNull);
    expect(vm.submitting, isFalse);
    expect(vm.submitFailed, isFalse);
    expect(store.readJson('${DailyWordViewModel.storagePrefix}2026-12-08'), isNull, reason: 'yeni günün kaydı boş kalır');
  });

  test('kayıt oturuma özgü: çıkışta (clearApiCache) silinir, başka kullanıcıya geçmez', () async {
    await guess(make(), 'KUBBE');
    expect(store.readJson('${DailyWordViewModel.storagePrefix}2026-12-07'), isNotNull);
    await store.clearApiCache();
    final other = make();
    expect(other.guesses, isEmpty);
    expect(other.status, WordStatus.playing);
  });

  test('misafirde "giriş gerekli" kesin sonuç sayılmaz; girişten sonra yeniden gönderilir', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(signInRequired: true)));
    final guest = make();
    await guess(guest, 'KUBBE');
    expect(guest.result?.signInRequired, isTrue);
    final saved = store.readJson('${DailyWordViewModel.storagePrefix}2026-12-07');
    expect(saved?['result'], isNull);

    // Giriş yapıldı: aynı ekranda yeniden dene ya da yeniden açılış sonucu sunucudan alır.
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 20)));
    await guest.retrySubmit();
    expect(guest.result?.awarded, 20);

    await store.writeJson('${DailyWordViewModel.storagePrefix}2026-12-07', {
      ...?saved,
      'result': const GameScoreResult(signInRequired: true).toJson(),
    });
    final again = make();
    await pumpEventQueue();
    expect(again.result?.awarded, 20);
    final calls = verify(() => repo.finish(GameIds.dailyWord, captureAny())).captured.cast<GameFinish>();
    expect(calls, hasLength(3));
    expect(calls.map((c) => c.sessionId).toSet(), {'word-2026-12-07'});
  });

  group('"doğru" şartı (panel eşiği) ve tekrar anahtarı', () {
    DailyWordViewModel withThreshold(int? threshold, {int max = 6}) =>
        DailyWordViewModel(repo, store, maxGuesses: max, threshold: threshold, clock: () => now, answers: const ['KUBBE']);

    test('eşik verilmezse varsayılan 6; sınırlara kırpılır (1–6)', () {
      expect(make().threshold, 6);
      expect(withThreshold(0).threshold, 1);
      expect(withThreshold(99).threshold, 6);
      expect(withThreshold(3).threshold, 3);
    });

    test('tam eşikte bulunca doğru: success, contentKey cevap', () async {
      final vm = withThreshold(3);
      await guess(vm, 'BEBEK');
      await guess(vm, 'HAMAM');
      expect(vm.overThreshold, isFalse);
      await guess(vm, 'KUBBE');
      expect(vm.status, WordStatus.won);
      expect(vm.success, isTrue);
      expect(vm.missedThreshold, isFalse);
      final f = lastFinish();
      expect(f.success, isTrue);
      expect(f.contentKey, 'KUBBE');
      expect(f.summary, 'Günün Kelimesi · 3/6');
    });

    test('eşikten bir fazlasında bulunca oyun "buldun" der ama tur için kaçtı', () async {
      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
      final vm = withThreshold(3);
      for (final w in ['BEBEK', 'HAMAM', 'KALEM']) {
        await guess(vm, w);
      }
      expect(vm.status, WordStatus.playing);
      expect(vm.overThreshold, isTrue, reason: 'tur için hak kalmadı, oyun sürüyor');
      await guess(vm, 'KUBBE');
      expect(vm.status, WordStatus.won);
      expect(vm.overThreshold, isFalse, reason: 'oyun bitti');
      expect(vm.success, isFalse);
      expect(vm.missedThreshold, isTrue);
      final f = lastFinish();
      expect(f.success, isFalse);
      expect(f.contentKey, 'KUBBE');
      expect(f.summary, 'Günün Kelimesi · 4/6');
    });

    test('Kolay Mod 8 hakla sürer; varsayılan eşikte 7. tahminde bulunan kelime kaçtı', () async {
      final vm = withThreshold(null, max: 8);
      for (var i = 0; i < 6; i++) {
        await guess(vm, 'HAMAM');
      }
      expect(vm.status, WordStatus.playing);
      expect(vm.guessesLeft, 2);
      expect(vm.overThreshold, isTrue);
      await guess(vm, 'KUBBE');
      expect(vm.status, WordStatus.won);
      expect(vm.missedThreshold, isTrue);
      expect(lastFinish().success, isFalse);
    });

    test('bulunamayan kelime: kaçtı ama şart notu yok (oyunun kendisi kaybedildi)', () async {
      final vm = withThreshold(2);
      for (var i = 0; i < 6; i++) {
        await guess(vm, 'HAMAM');
      }
      expect(vm.status, WordStatus.lost);
      expect(vm.success, isFalse);
      expect(vm.missedThreshold, isFalse);
      expect(lastFinish().contentKey, 'KUBBE');
    });

    test('başlanmış gün başladığı eşikle sürer; biten gün panel değişse de aynı sonucu gösterir', () async {
      final vm = withThreshold(2);
      await guess(vm, 'BEBEK');
      expect(store.readJson('${DailyWordViewModel.storagePrefix}2026-12-07')!['threshold'], 2);
      final again = withThreshold(5);
      expect(again.threshold, 2);
      await guess(again, 'HAMAM');
      await guess(again, 'KUBBE');
      expect(again.missedThreshold, isTrue);

      final reopened = withThreshold(6);
      await pumpEventQueue();
      expect(reopened.threshold, 2);
      expect(reopened.missedThreshold, isTrue);
      verify(() => repo.finish(any(), any())).called(1);
    });

    test('kayıttaki cevapla sürer: liste gün içinde değişse de tahminler eski kelimeye göre değerlendirilir', () async {
      await guess(make(), 'BEBEK');
      expect(store.readJson('${DailyWordViewModel.storagePrefix}2026-12-07')!['answer'], 'KUBBE');

      // Uygulama güncellendi, bugünün kelimesi listede başka.
      final updated = DailyWordViewModel(repo, store, clock: () => now, answers: const ['HAMAM']);
      expect(updated.answer, 'KUBBE');
      expect(updated.contentKey, 'KUBBE');
      await guess(updated, 'KUBBE');
      expect(updated.status, WordStatus.won);

      // Cevapsız eski kayıt: bugünün kelimesi.
      await store.writeJson('${DailyWordViewModel.storagePrefix}2026-12-07', {
        'guesses': ['BEBEK'],
        'max': 6,
      });
      final legacy = DailyWordViewModel(repo, store, clock: () => now, answers: const ['HAMAM']);
      expect(legacy.answer, 'HAMAM');
      expect(legacy.guesses, ['BEBEK']);
    });
  });
}
