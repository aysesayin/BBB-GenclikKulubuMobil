import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/data/group_bank.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/view_model/groups_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

void main() {
  late _Repo repo;
  late CacheStore store;
  var now = DateTime(2026, 12, 16, 10);
  const key = '${GroupsViewModel.storagePrefixValue}2026-12-16';

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    repo = _Repo();
    now = DateTime(2026, 12, 16, 10);
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 30)));
  });

  GroupsViewModel make({int seed = 1}) => GroupsViewModel(repo, store, clock: () => now, random: math.Random(seed));

  List<String> words(GroupsViewModel vm, int group) => vm.puzzle.groups[group].words;

  void pick(GroupsViewModel vm, Iterable<String> ws) {
    for (final w in ws) {
      vm.toggle(w);
    }
  }

  Future<void> guess(GroupsViewModel vm, Iterable<String> ws) async {
    vm.clearSelection();
    pick(vm, ws);
    expect(vm.canSubmit, isTrue, reason: 'seçim: $ws');
    await vm.submitGuess();
  }

  /// Aynı tahmin iki kez denenmesin diye her yanlışta başka bir karışım: grup 0'dan 2, grup 1'den 2 kelime.
  List<String> wrongGuess(GroupsViewModel vm, int n) => [words(vm, 0)[n % 4], words(vm, 0)[(n + 1) % 4], words(vm, 1)[n % 4], words(vm, 1)[(n + 1) % 4]];

  GameFinish lastFinish() => verify(() => repo.finish(GameIds.groups, captureAny())).captured.last as GameFinish;

  test('günün bulmacası: GroupBank.daily ile aynı, 16 kelime; gün ve sonraki bulmaca saati', () {
    final vm = make();
    final expected = GroupBank.daily(dayNumberOf(now));
    expect([for (final g in vm.puzzle.groups) g.words], [for (final g in expected.groups) g.words]);
    expect(vm.board, expected.board);
    expect(vm.board, hasLength(16));
    expect(vm.day, '2026-12-16');
    expect(vm.nextPuzzleAt, DateTime(2026, 12, 17));
    expect(vm.mistakesLeft, 4);
    expect(vm.finished, isFalse);
    expect(vm.missedGroups, isEmpty);
    expect(vm.shareGrid, isEmpty);
  });

  test('seçim: en çok 4 kelime, ikinci dokunuş kaldırır, tahtada olmayan yok sayılır, temizle', () {
    final vm = make();
    final b = vm.board;
    pick(vm, b.take(5));
    expect(vm.selected, b.take(4).toList());
    expect(vm.isSelected(b[4]), isFalse);
    expect(vm.canSubmit, isTrue);
    vm.toggle(b[1]);
    expect(vm.selected, [b[0], b[2], b[3]]);
    expect(vm.canSubmit, isFalse);
    vm.toggle('Yok böyle kelime');
    expect(vm.selected, hasLength(3));
    vm.toggle(b[4]);
    expect(vm.selected, [b[0], b[2], b[3], b[4]]);
    vm.clearSelection();
    expect(vm.selected, isEmpty);
    expect(vm.canSubmit, isFalse);
  });

  test('3 kelimeyle gönderim olmaz', () async {
    final vm = make();
    pick(vm, words(vm, 0).take(3));
    await vm.submitGuess();
    expect(vm.mistakes, 0);
    expect(vm.notice, isNull);
    expect(vm.shareGrid, isEmpty);
  });

  test('karıştır: aynı kelimeler başka sırada (verilen Random ile), seçim kalır, kayda girmez', () async {
    final vm = make(seed: 7);
    final before = vm.board;
    vm.toggle(before.first);
    vm.shuffleBoard();
    expect(vm.board, [...before]..shuffle(math.Random(7)));
    expect(vm.board, unorderedEquals(before));
    expect(vm.board, isNot(before));
    expect(vm.selected, [before.first]);

    // Bir tahminden sonra kayıt yazılır; yeniden açınca diziliş bulmacanın kendi sırasıdır.
    await guess(vm, words(vm, 3));
    final again = make();
    expect(again.board, [for (final w in GroupBank.daily(dayNumberOf(now)).board) if (!words(vm, 3).contains(w)) w]);
  });

  test('doğru tahmin: grup açılır, kelimeler tahtadan kalkar, seçim temizlenir, hata yok', () async {
    final vm = make();
    // Seçim sırası önemsiz.
    await guess(vm, words(vm, 2).reversed);
    expect(vm.solvedGroups.map((g) => g.category.id), [vm.puzzle.groups[2].category.id]);
    expect(vm.board, hasLength(12));
    expect(vm.board.any(words(vm, 2).contains), isFalse);
    expect(vm.selected, isEmpty);
    expect(vm.notice, isNull);
    expect(vm.mistakes, 0);
    expect(vm.finished, isFalse);
    // Açılan kelime artık seçilemez.
    vm.toggle(words(vm, 2).first);
    expect(vm.selected, isEmpty);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('3/4 doğru: "Bir kelime eksik!", bir hata gider, seçim kalır; yeni seçim uyarıyı kaldırır', () async {
    final vm = make();
    final sel = [...words(vm, 0).take(3), words(vm, 1).first];
    await guess(vm, sel);
    expect(vm.notice, GroupsNotice.oneAway);
    expect(vm.mistakes, 1);
    expect(vm.mistakesLeft, 3);
    expect(vm.selected, sel);
    expect(vm.solvedGroups, isEmpty);
    expect(vm.board, hasLength(16));
    vm.toggle(sel.last);
    expect(vm.notice, isNull);
  });

  test('yanlış (2+2): "aynı grupta değil", bir hata gider', () async {
    final vm = make();
    await guess(vm, wrongGuess(vm, 0));
    expect(vm.notice, GroupsNotice.wrong);
    expect(vm.mistakes, 1);
  });

  test('aynı tahmin yeniden (başka sırayla): hata gitmez, tahmin sayılmaz, "zaten denedin"', () async {
    final vm = make();
    final sel = wrongGuess(vm, 0);
    await guess(vm, sel);
    expect(vm.mistakes, 1);
    final grid = vm.shareGrid;
    await guess(vm, sel.reversed);
    expect(vm.notice, GroupsNotice.alreadyTried);
    expect(vm.mistakes, 1);
    expect(vm.shareGrid, grid);
    // Gönder düğmesine yeniden basmak da hata yazmaz.
    await vm.submitGuess();
    expect(vm.mistakes, 1);
  });

  test('kazanma: complete bir kez, finish game-dortlu-bul / groups-<gün> / success:true; sonra giriş yok', () async {
    final vm = make();
    vm.toggle(words(vm, 0).first); // süre ilk dokunuşta başlar
    vm.clearSelection();
    now = now.add(const Duration(minutes: 3));
    await guess(vm, wrongGuess(vm, 0));
    for (var g = 0; g < 4; g++) {
      verifyNever(() => repo.finish(any(), any()));
      await guess(vm, words(vm, g));
    }
    expect(vm.won, isTrue);
    expect(vm.lost, isFalse);
    expect(vm.finished, isTrue);
    expect(vm.finishedNow, isTrue);
    expect(vm.board, isEmpty);
    expect(vm.missedGroups, isEmpty);
    expect(vm.result?.awarded, 30);
    final f = lastFinish();
    expect(f.sessionId, 'groups-2026-12-16');
    expect(f.success, isTrue);
    expect(f.moves, 5);
    expect(f.score, 1);
    expect(f.durationMs, const Duration(minutes: 3).inMilliseconds);
    expect(f.summary, 'Dörtlü Bul · 1 hata');
    verifyNoMoreInteractions(repo);

    // Bitmiş günde seçim ve gönderim yok sayılır.
    vm.toggle(words(vm, 0).first);
    expect(vm.selected, isEmpty);
    vm.shuffleBoard();
    await vm.submitGuess();
    verifyNoMoreInteractions(repo);

    // Yeniden açınca: bitti, kutlama yok, sonuç kayıtta, yeniden gönderilmez.
    final again = make();
    await pumpEventQueue();
    expect(again.won, isTrue);
    expect(again.finishedNow, isFalse);
    expect(again.result?.awarded, 30);
    expect(again.solvedGroups, hasLength(4));
    expect(again.shareGrid, vm.shareGrid);
    verifyNoMoreInteractions(repo);
  });

  test('kaybetme: 4 hatada biter, bulunamayan gruplar zorluk sırasıyla gösterilir, finish success:false', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    final vm = make();
    final g0 = words(vm, 0), g2 = words(vm, 2), g3 = words(vm, 3);
    await guess(vm, words(vm, 1));
    for (final wrong in [
      [g0[0], g0[1], g2[0], g2[1]],
      [g0[2], g0[3], g2[2], g2[3]],
      [g0[0], g0[1], g3[0], g3[1]],
    ]) {
      await guess(vm, wrong);
      expect(vm.notice, GroupsNotice.wrong);
      expect(vm.finished, isFalse);
    }
    verifyNever(() => repo.finish(any(), any()));
    await guess(vm, [g2[0], g2[1], g3[2], g3[3]]);
    expect(vm.lost, isTrue);
    expect(vm.won, isFalse);
    expect(vm.finished, isTrue);
    expect(vm.mistakesLeft, 0);
    expect(vm.selected, isEmpty);
    expect(vm.solvedGroups.map((g) => g.category.level), [1]);
    expect(vm.missedGroups.map((g) => g.category.level), [0, 2, 3]);
    final f = lastFinish();
    expect(f.sessionId, 'groups-2026-12-16');
    expect(f.success, isFalse);
    expect(f.moves, 5);
    expect(f.score, 4);
    expect(f.summary, 'Dörtlü Bul · 4 hata');
    verifyNoMoreInteractions(repo);

    vm.toggle(vm.board.first);
    expect(vm.selected, isEmpty);

    final again = make();
    await pumpEventQueue();
    expect(again.lost, isTrue);
    expect(again.missedGroups.map((g) => g.category.level), [0, 2, 3]);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('yarıda bırakılan gün geri yüklenir: açılan gruplar, tahta, hatalar, denenenler, ızgara', () async {
    final vm = make();
    await guess(vm, words(vm, 0));
    final wrong = [words(vm, 1)[0], words(vm, 1)[1], words(vm, 2)[0], words(vm, 2)[1]];
    await guess(vm, wrong);
    expect(vm.mistakes, 1);

    final again = make();
    expect(again.solvedGroups.map((g) => g.category.id), [vm.puzzle.groups[0].category.id]);
    expect(again.board, [for (final w in vm.puzzle.board) if (!words(vm, 0).contains(w)) w]);
    expect(again.mistakes, 1);
    expect(again.finished, isFalse);
    expect(again.shareGrid, vm.shareGrid);
    expect(again.selected, isEmpty);
    await guess(again, wrong);
    expect(again.notice, GroupsNotice.alreadyTried);
    expect(again.mistakes, 1);
  });

  test('başka bulmacaya ait kayıt okunmaz (kelime bankası değişti)', () async {
    await store.writeJson(key, {
      'v': 1,
      'puzzle': 'eski|bulmaca',
      'solved': [0, 1],
      'mistakes': 3,
      'guesses': [
        [0, 0, 0, 0],
      ],
    });
    final vm = make();
    expect(vm.solvedGroups, isEmpty);
    expect(vm.mistakes, 0);
    expect(vm.board, hasLength(16));
    expect(vm.shareGrid, isEmpty);
  });

  test('bozuk kayıt güvenle okunur (aralık dışı grup, sınır dışı hata sayısı)', () async {
    final first = make();
    await guess(first, words(first, 0));
    final saved = store.readJson(key)!;
    await store.writeJson(key, {
      ...saved,
      'solved': [0, 0, 9, -1, 'x'],
      'mistakes': 99,
    });
    final vm = make();
    expect(vm.solvedGroups, hasLength(1));
    expect(vm.mistakes, 4);
    expect(vm.lost, isTrue);
  });

  test('paylaşım ızgarası: her tahmin bir satır, renk grubun zorluğuna göre', () async {
    final vm = make();
    await guess(vm, [...words(vm, 0).take(3), words(vm, 1).first]);
    await guess(vm, words(vm, 3));
    await guess(vm, [words(vm, 0)[0], words(vm, 0)[1], words(vm, 2)[0], words(vm, 2)[1]]);
    expect(vm.shareGrid, '🟨🟨🟨🟩\n🟪🟪🟪🟪\n🟨🟨🟦🟦');
  });

  test('gece yarısı: checkDay yeni güne geçer, dünkü bulmaca ve kayıt bırakılır', () async {
    final vm = make();
    await guess(vm, words(vm, 0));
    now = DateTime(2026, 12, 17, 0, 0, 5);
    var notified = 0;
    vm
      ..addListener(() => notified++)
      ..checkDay();
    expect(notified, 1);
    expect(vm.day, '2026-12-17');
    expect(vm.board, GroupBank.daily(dayNumberOf(now)).board);
    expect(vm.solvedGroups, isEmpty);
    expect(vm.mistakes, 0);
    await pumpEventQueue();
    expect(store.readJson(key), isNull, reason: 'dünün kaydı silinir');
    // Aynı gün içinde checkDay bir şey yapmaz.
    vm.checkDay();
    expect(notified, 1);
  });

  test('gönderim başarısızsa yeniden denenebilir; açılışta da yeniden gönderilir', () async {
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    for (var g = 0; g < 4; g++) {
      await guess(vm, words(vm, g));
    }
    expect(vm.won, isTrue);
    expect(vm.submitFailed, isTrue);
    expect(vm.result, isNull);

    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 30)));
    await vm.retrySubmit();
    expect(vm.submitFailed, isFalse);
    expect(vm.result?.awarded, 30);
    final f = lastFinish();
    expect(f.sessionId, 'groups-2026-12-16');
    expect(f.success, isTrue);
  });

  group('"doğru" şartı (panel eşiği) ve tekrar anahtarı', () {
    GroupsViewModel withThreshold(int? threshold) => GroupsViewModel(repo, store, clock: () => now, threshold: threshold, random: math.Random(1));

    /// [mistakes] yanlış tahminden sonra 4 grubu da bulur.
    Future<void> winWith(GroupsViewModel vm, int mistakes) async {
      for (var i = 0; i < mistakes; i++) {
        await guess(vm, wrongGuess(vm, i));
      }
      for (var g = 0; g < GroupBank.groupCount; g++) {
        await guess(vm, words(vm, g));
      }
    }

    test('eşik verilmezse varsayılan 3 (oyunun kendi sınırı); sınırlara kırpılır (0–3)', () {
      final vm = make();
      expect(vm.threshold, 3);
      expect(vm.thresholdStricter, isFalse);
      expect(withThreshold(-2).threshold, 0);
      expect(withThreshold(9).threshold, 3);
      expect(withThreshold(2).thresholdStricter, isTrue);
    });

    test('varsayılan eşikte 3 hatayla bulmak doğru (oyun 4. hatada biter)', () async {
      final vm = make();
      await winWith(vm, 3);
      expect(vm.won, isTrue);
      expect(vm.success, isTrue);
      expect(lastFinish().success, isTrue);
    });

    test('tam eşikte (1 hata) doğru', () async {
      final vm = withThreshold(1);
      await winWith(vm, 1);
      expect(vm.success, isTrue);
      expect(vm.missedThreshold, isFalse);
      expect(lastFinish().success, isTrue);
    });

    test('eşikten bir fazla hatayla bulunca oyun kutlanır ama tur için kaçtı', () async {
      final vm = withThreshold(1);
      await winWith(vm, 2);
      expect(vm.won, isTrue);
      expect(vm.success, isFalse);
      expect(vm.missedThreshold, isTrue);
      final f = lastFinish();
      expect(f.success, isFalse);
      expect(f.summary, 'Dörtlü Bul · 2 hata');
    });

    test('eşik 0: hatasız doğru; kaybedilen oyunda şart notu yok', () async {
      final clean = withThreshold(0);
      await winWith(clean, 0);
      expect(clean.success, isTrue);

      now = now.add(const Duration(days: 1));
      final lost = withThreshold(0);
      for (var i = 0; i < 4; i++) {
        await guess(lost, wrongGuess(lost, i));
      }
      expect(lost.lost, isTrue);
      expect(lost.success, isFalse);
      expect(lost.missedThreshold, isFalse);
    });

    test('contentKey: tahtadaki 16 kelime sıralı, | ile; gönderime girer', () async {
      final vm = make();
      final expected = ([...GroupBank.daily(dayNumberOf(now)).board]..sort()).join('|');
      expect(vm.contentKey, expected);
      expect(vm.contentKey.split('|'), hasLength(16));
      // Karıştırma ve açılan gruplar anahtarı değiştirmez.
      vm.shuffleBoard();
      await guess(vm, words(vm, 0));
      expect(vm.contentKey, expected);
      for (var g = 1; g < GroupBank.groupCount; g++) {
        await guess(vm, words(vm, g));
      }
      expect(lastFinish().contentKey, expected);
    });

    test('başlanmış gün başladığı eşikle sürer (panel arada değişse de)', () async {
      final vm = withThreshold(1);
      await guess(vm, wrongGuess(vm, 0));
      expect(store.readJson(key)!['threshold'], 1);
      final again = withThreshold(3);
      expect(again.threshold, 1);
      await guess(again, wrongGuess(again, 1));
      for (var g = 0; g < GroupBank.groupCount; g++) {
        await guess(again, words(again, g));
      }
      expect(again.missedThreshold, isTrue);
      expect(lastFinish().success, isFalse);
    });
  });
}
