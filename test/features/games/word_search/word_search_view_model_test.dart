import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_generator.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_puzzle.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/data/hunt_themes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word_search/view_model/word_search_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

void main() {
  late _Repo repo;
  late CacheStore store;
  late DateTime now;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    repo = _Repo();
    now = DateTime(2026, 12, 17, 10);
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 20)));
  });

  WordSearchViewModel make({String language = 'tr', Duration hint = Duration.zero}) =>
      WordSearchViewModel(repo, store, clock: () => now, language: language, hintDuration: hint);

  String keyOf(DateTime d) => '${WordSearchViewModel.storagePrefixValue}${dayKeyOf(d)}';

  /// Hiçbir kelimenin iki ucu olmayan düz çizgi (yanlış seçim için).
  (HuntCell, HuntCell) wrongLine(WordSearchViewModel vm) {
    for (var r = 0; r < vm.puzzle.size; r++) {
      final a = HuntCell(r, 0);
      final b = HuntCell(r, 2);
      if (!vm.placements.any((p) => p.matches(a, b))) return (a, b);
    }
    throw StateError('yok');
  }

  test('günün bulmacası: temadan 7 kelime, herkese aynı (gün ve dil tohumlu)', () {
    final vm = make();
    final expected = HuntGenerator.forDay(dayNumberOf(now), 'tr');
    expect(vm.puzzle.letters, expected.letters);
    expect(vm.theme, expected.theme);
    expect(vm.total, 7);
    expect(vm.foundCount, 0);
    expect(vm.finished, isFalse);
    expect(HuntThemes.wordsOf(vm.theme, 'tr'), containsAll([for (final p in vm.placements) p.word]));

    final en = make(language: 'en');
    expect(en.puzzle.language, 'en');
    expect(en.theme, vm.theme);
    expect(HuntThemes.wordsOf(vm.theme, 'en'), containsAll([for (final p in en.placements) p.word]));
  });

  test('doğru seçim (iki yönde de), zaten bulunan, yanlış ve geçersiz seçim', () async {
    final vm = make();
    final a = vm.placements[0];
    final b = vm.placements[1];

    expect(vm.select(a.start, a.end), HuntPick.found);
    expect(vm.isFound(a), isTrue);
    expect(vm.select(b.end, b.start), HuntPick.found, reason: 'tersten çekilen seçim de sayılır');
    expect(vm.found, [a.word, b.word]);
    expect(vm.select(a.end, a.start), HuntPick.already);
    expect(vm.foundCount, 2);

    final (x, y) = wrongLine(vm);
    expect(vm.select(x, y), HuntPick.wrong);
    expect(vm.misses, 1);
    expect(vm.select(const HuntCell(0, 0), const HuntCell(1, 2)), HuntPick.invalid);
    expect(vm.select(const HuntCell(0, 0), const HuntCell(0, 0)), HuntPick.invalid);
    expect(vm.misses, 1);

    await vm.settled;
    final saved = store.readJson(keyOf(now))!;
    expect(saved['found'], [a.word, b.word]);
    expect(saved['misses'], 1);
    expect(saved['lang'], 'tr');
    verifyNever(() => repo.finish(any(), any()));
  });

  test('dokunarak seçim: ilk dokunuş başlangıç, aynı hücre bırakır, çizgi dışı yeni başlangıç, çizgide seçer', () {
    final vm = make();
    final p = vm.placements.first;
    expect(vm.tapCell(p.start), isNull);
    expect(vm.anchor, p.start);
    expect(vm.tapCell(p.start), isNull);
    expect(vm.anchor, isNull);

    expect(vm.tapCell(const HuntCell(0, 0)), isNull);
    const off = HuntCell(1, 2);
    expect(vm.tapCell(off), isNull, reason: '(0,0)–(1,2) düz çizgi değil');
    expect(vm.anchor, off);

    vm
      ..clearAnchor()
      ..tapCell(p.start);
    expect(vm.tapCell(p.end), HuntPick.found);
    expect(vm.anchor, isNull);
    expect(vm.isFound(p), isTrue);
  });

  test('ipucu: bulunmamış kelimenin ilk harfi süre boyunca vurgulanır, sayılır ve kaydedilir', () async {
    final vm = make(hint: const Duration(milliseconds: 20));
    final first = vm.placements[0];
    vm.select(first.start, first.end);

    final h = vm.hint()!;
    expect(h.word, isNot(first.word));
    expect(vm.hintCell, h.start);
    expect(vm.hints, 1);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(vm.hintCell, isNull);

    // Vurgulanan kelime bulununca vurgu hemen kalkar.
    final h2 = vm.hint()!;
    expect(vm.hints, 2);
    vm.select(h2.start, h2.end);
    expect(vm.hintCell, isNull);
    await vm.settled;
    expect(store.readJson(keyOf(now))!['hints'], 2);
  });

  test('süre ekran açıkken işler; duraklatınca durur, kayıtla yeniden açılınca kaldığı yerden sürer', () async {
    final vm = make();
    now = now.add(const Duration(seconds: 30));
    expect(vm.elapsed, const Duration(seconds: 30));
    vm.pause();
    now = now.add(const Duration(minutes: 5));
    expect(vm.elapsed, const Duration(seconds: 30));
    expect(vm.running, isFalse);
    vm.resume();
    now = now.add(const Duration(seconds: 10));
    expect(vm.elapsed, const Duration(seconds: 40));

    final p = vm.placements.first;
    vm.select(p.start, p.end);
    vm.dispose(); // ekran kapandı: süre kaydedilir
    now = now.add(const Duration(hours: 1));

    final again = make();
    expect(again.found, [p.word]);
    expect(again.elapsed, const Duration(seconds: 40));
    now = now.add(const Duration(seconds: 5));
    expect(again.elapsed, const Duration(seconds: 45));
  });

  test('hepsi bulununca biter: süre durur, sonuç bir kez gönderilir, yeniden açılışta oynanmaz', () async {
    final vm = make();
    vm.hint();
    for (final (i, p) in vm.placements.indexed) {
      now = now.add(const Duration(seconds: 10));
      expect(vm.finishedNow, isFalse);
      expect(vm.select(p.start, p.end), HuntPick.found, reason: '$i');
    }
    expect(vm.finished, isTrue);
    expect(vm.finishedNow, isTrue);
    await vm.settled;

    final sent = verify(() => repo.finish(GameIds.wordSearch, captureAny())).captured.single as GameFinish;
    expect(sent.sessionId, 'wordsearch-${dayKeyOf(now)}');
    expect(sent.durationMs, 70000);
    expect(sent.score, 7);
    expect(sent.success, isTrue);
    expect(sent.summary, contains('1 ipucu'));
    expect(vm.result?.awarded, 20);

    now = now.add(const Duration(minutes: 3));
    expect(vm.elapsed, const Duration(seconds: 70));
    expect(vm.select(vm.placements[0].start, vm.placements[0].end), HuntPick.invalid);
    expect(vm.hint(), isNull);

    final again = make();
    expect(again.finished, isTrue);
    expect(again.finishedNow, isFalse);
    expect(again.hints, 1);
    expect(again.elapsed, const Duration(seconds: 70));
    expect(again.result?.awarded, 20);
    await again.settled;
    verifyNoMoreInteractions(repo);
  });

  test('yalnız açılıp kapanan gün dili kilitlemez: ilerleme yoksa arayüz dilinde baştan', () async {
    final vm = make();
    now = now.add(const Duration(seconds: 20));
    vm.dispose();
    await vm.settled;
    expect(store.readJson(keyOf(now))!['lang'], 'tr');

    final en = make(language: 'en');
    expect(en.puzzle.language, 'en');
    expect(en.elapsed, Duration.zero);
  });

  test('başlamış gün kayıttaki dille sürer; gece yarısı geçince yeni bulmaca', () async {
    final vm = make();
    final p = vm.placements.first;
    vm.select(p.start, p.end);
    await vm.settled;

    final en = make(language: 'en');
    expect(en.puzzle.language, 'tr');
    expect(en.found, [p.word]);

    now = DateTime(2026, 12, 18, 0, 0, 5);
    en.checkDay();
    expect(en.day, '2026-12-18');
    expect(en.puzzle.language, 'en');
    expect(en.foundCount, 0);
    expect(en.elapsed, Duration.zero);
    expect(en.theme, HuntGenerator.themeOf(dayNumberOf(now)));
  });

  group('"doğru" şartı (panel eşiği) ve tekrar anahtarı', () {
    WordSearchViewModel withThreshold(int? threshold) =>
        WordSearchViewModel(repo, store, clock: () => now, language: 'tr', hintDuration: Duration.zero, threshold: threshold);

    Future<GameFinish> finishWith(WordSearchViewModel vm, int hints) async {
      for (var i = 0; i < hints; i++) {
        vm.hint();
      }
      for (final p in vm.placements) {
        vm.select(p.start, p.end);
      }
      await vm.settled;
      return verify(() => repo.finish(GameIds.wordSearch, captureAny())).captured.last as GameFinish;
    }

    test('eşik verilmezse varsayılan 2; sınırlara kırpılır (0–10)', () {
      expect(make().threshold, 2);
      expect(withThreshold(-1).threshold, 0);
      expect(withThreshold(50).threshold, 10);
    });

    test('tam eşikte (2 ipucu) doğru; güvenli ipucu sayısı azalır', () async {
      final vm = withThreshold(2);
      expect(vm.safeHintsLeft, 2);
      vm.hint();
      expect(vm.safeHintsLeft, 1);
      final f = await finishWith(vm, 1);
      expect(vm.hints, 2);
      expect(vm.safeHintsLeft, 0);
      expect(vm.success, isTrue);
      expect(vm.missedThreshold, isFalse);
      expect(f.success, isTrue);
    });

    test('eşikten bir fazla ipucuyla biten bulmaca tur için kaçtı', () async {
      final vm = withThreshold(2);
      final f = await finishWith(vm, 3);
      expect(vm.finished, isTrue);
      expect(vm.success, isFalse);
      expect(vm.missedThreshold, isTrue);
      expect(vm.safeHintsLeft, 0);
      expect(f.success, isFalse);
      expect(f.summary, contains('3 ipucu'));
    });

    test('eşik 0: ipucusuz doğru, tek ipucu kaçtı', () async {
      final clean = withThreshold(0);
      expect((await finishWith(clean, 0)).success, isTrue);

      now = now.add(const Duration(days: 1));
      final hinted = withThreshold(0);
      expect((await finishWith(hinted, 1)).success, isFalse);
    });

    test('contentKey: ızgaranın kelimeleri sıralı, | ile; gönderime girer', () async {
      final vm = make();
      final expected = ([for (final p in vm.placements) p.word]..sort()).join('|');
      expect(vm.contentKey, expected);
      expect(vm.contentKey.split('|'), hasLength(vm.total));
      final f = await finishWith(vm, 0);
      expect(f.contentKey, expected);

      // Aynı gün aynı dil aynı anahtar; başka dilde o dilin kelimeleri.
      expect(make().contentKey, expected);
      now = now.add(const Duration(days: 1));
      final en = make(language: 'en');
      expect(en.contentKey, ([for (final p in en.placements) p.word]..sort()).join('|'));
    });

    test('başlanmış gün başladığı eşikle sürer (panel arada değişse de)', () async {
      final vm = withThreshold(1);
      vm.hint();
      await vm.settled;
      expect(store.readJson(keyOf(now))!['threshold'], 1);
      final again = withThreshold(5);
      expect(again.threshold, 1);
      expect(again.safeHintsLeft, 0);
      final f = await finishWith(again, 1);
      expect(again.hints, 2);
      expect(f.success, isFalse);
    });
  });
}
