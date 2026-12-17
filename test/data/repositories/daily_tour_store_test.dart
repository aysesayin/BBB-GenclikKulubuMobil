import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_seen_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Günün Turu: günün seçimi, kilit, bitiş kaydı, gün değişimi, paylaşım, eski kayıtların silinmesi; tur puanı için
/// hafta şeridi, hatasız gün ve puan sonuçları; tekrar koruması (daha önceki bir günde çözülen içerik).
void main() {
  const pool = DailyTourController.pool;
  const catalog = [
    Game(id: GameIds.dailyWord, title: 'Günün Kelimesi', kind: GameKind.dailyWord),
    Game(id: GameIds.whereIsIt, title: 'Nerede Bu?', kind: GameKind.whereIsIt),
    Game(id: GameIds.puzzle, title: 'Bursa Yapbozu', kind: GameKind.puzzle),
    Game(id: GameIds.groups, title: 'Dörtlü Bul', kind: GameKind.groups),
    Game(id: GameIds.older, title: 'Hangisi Daha Eski?', kind: GameKind.older),
    Game(id: GameIds.memory, title: 'Hafıza Kartları', kind: GameKind.memory),
  ];
  // Bu katalogda havuzun 5 oyunu var (yeni bulmacalar yok): 16 Aralık 2026, gün 349, 349*3 % 5 = 2 → Yapboz, Dörtlü Bul,
  // Hangisi Daha Eski?
  final wed = DateTime(2026, 12, 16, 10);
  GameFinish fin(String summary, {bool success = true}) => GameFinish(sessionId: summary, durationMs: 1000, success: success, summary: summary);

  group('günün seçimi', () {
    test('herkese aynı gün aynı 3 oyun: (d*3) % n\'den başlayan ardışık oyunlar, döngüsel', () {
      expect(dayNumberOf(wed), 349);
      expect(pool, hasLength(8));
      // 349*3 % 8 = 7 → sondan başa döner
      expect(DailyTourController.pick(wed, pool), [GameIds.sudoku, GameIds.dailyWord, GameIds.whereIsIt]);
      expect(DailyTourController.pick(DateTime(2026, 12, 16, 23, 59), pool), DailyTourController.pick(wed, pool), reason: 'gün içinde değişmez');
      // 350*3 % 8 = 2
      expect(DailyTourController.pick(DateTime(2026, 12, 17), pool), [GameIds.puzzle, GameIds.groups, GameIds.older]);
      // 351*3 % 8 = 5
      expect(DailyTourController.pick(DateTime(2026, 12, 18), pool), [GameIds.wordSearch, GameIds.target, GameIds.sudoku]);
      // Eski 5 oyunluk katalogda: 349*3 % 5 = 2
      final five = DailyTourController.availableIn(catalog);
      expect(DailyTourController.pick(wed, five), [GameIds.puzzle, GameIds.groups, GameIds.older]);
    });

    test('dengeli: art arda havuz boyu (8) günde her oyun tam 3 kez, her gün 3 farklı oyun', () {
      for (var start = 0; start < 40; start++) {
        final counts = <String, int>{};
        for (var i = 0; i < pool.length; i++) {
          final ids = DailyTourController.pick(DateTime(2026, 11, 1 + start + i), pool);
          expect(ids.toSet(), hasLength(3));
          for (final id in ids) {
            counts[id] = (counts[id] ?? 0) + 1;
          }
        }
        expect(counts, {for (final id in pool) id: 3}, reason: '${start + 1}. günden başlayan ${pool.length} gün');
      }
    });

    test('havuz katalogla kesişir, katalog sırası korunur; Hafıza, rekor oyunları ve Bilgi Yarışması turda yok', () {
      expect(DailyTourController.availableIn(catalog), pool.take(5));
      expect(
        DailyTourController.availableIn(const [
          ...catalog,
          Game(id: GameIds.wordSearch, title: 'Kelime Avı', kind: GameKind.wordSearch),
          Game(id: GameIds.target, title: 'Hedef Sayı', kind: GameKind.target),
          Game(id: GameIds.sudoku, title: 'Mini Sudoku', kind: GameKind.sudoku),
          Game(id: GameIds.speedTap, title: 'Hızlı Parmak', kind: GameKind.speedTap),
          Game(id: GameIds.mathSprint, title: 'Hızlı Hesap', kind: GameKind.mathSprint),
        ]),
        pool,
      );
      expect(
        DailyTourController.availableIn(const [
          Game(id: GameIds.memory, title: 'H'),
          Game(id: GameIds.older, title: 'E'),
          Game(id: GameIds.quiz, title: 'B'),
          Game(id: GameIds.dailyWord, title: 'K'),
        ]),
        [GameIds.older, GameIds.dailyWord],
      );
      expect(DailyTourController.availableIn(null), pool, reason: 'katalog yüklenmeden havuzun tamamı');
    });

    test('3 ya da daha az oyun: tur eldekiler; hiç yoksa tur yok', () async {
      SharedPreferences.setMockInitialValues({});
      expect(DailyTourController.pick(wed, [GameIds.older, GameIds.puzzle]), [GameIds.older, GameIds.puzzle]);
      expect(DailyTourController.pick(wed, [GameIds.whereIsIt]), [GameIds.whereIsIt]);
      expect(DailyTourController.pick(wed, const []), isEmpty);
      final four = DailyTourController.pick(wed, [GameIds.dailyWord, GameIds.whereIsIt, GameIds.puzzle, GameIds.groups]);
      expect(four.toSet(), hasLength(3));

      final c = DailyTourController(await CacheStore.create(), clock: () => wed);
      await c.load(const [Game(id: GameIds.memory, title: 'H'), Game(id: GameIds.groups, title: 'D')]);
      expect(c.today!.steps.map((s) => s.gameId), [GameIds.groups]);
      await c.load(const [Game(id: GameIds.memory, title: 'H')]);
      expect(c.today, isNull);
      expect(c.complete, isFalse);
    });
  });

  group('DailyTourController', () {
    late CacheStore store;
    late DateTime now;
    late DailyTourController c;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = await CacheStore.create();
      now = wed;
      c = DailyTourController(store, clock: () => now);
      await c.load(catalog);
    });

    test('ilk adım açık, sonrakiler sırayla kilitli; biten adım bir sonrakini açar (kazansın kaybetsin)', () async {
      var tour = c.today!;
      expect(tour.steps.map((s) => s.gameId), [GameIds.puzzle, GameIds.groups, GameIds.older]);
      expect(tour.day, '2026-12-16');
      expect([for (var i = 0; i < 3; i++) tour.isLocked(i)], [false, true, true]);
      expect(tour.currentIndex, 0);

      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24', success: false));
      tour = c.today!;
      expect([for (var i = 0; i < 3; i++) tour.isLocked(i)], [false, false, true], reason: 'kayıp da bitmiş sayılır');
      expect((tour.currentIndex, tour.doneCount, tour.complete), (1, 1, false));
    });

    test('derin bağlantıyla bitirilen adım turda sayılır; ondan sonraki adım açılır', () async {
      await c.markFinished(GameIds.groups, fin('Dörtlü Bul · 1 hata'));
      final tour = c.today!;
      expect(tour.steps[1].finished, isTrue);
      expect([for (var i = 0; i < 3; i++) tour.isLocked(i)], [false, false, false]);
      expect(tour.currentIndex, 0, reason: 'sıradaki yine ilk bitmemiş adım');
      expect(c.nextAfter(GameIds.groups), GameIds.older);
    });

    test('bitiş kaydı: sonuç ve özet saklanır, aynı gün ikinci bitiş değiştirmez, havuz dışı oyun yok sayılır', () async {
      var notified = 0;
      c.addListener(() => notified++);
      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 9:99', success: false));
      await c.markFinished(GameIds.memory, fin('Hafıza Kartları · 8 hamle'));
      await c.markFinished(GameIds.quiz, fin('Bilgi Yarışması · 7/10'));
      expect(notified, 1);
      final step = c.today!.steps.first;
      expect((step.finished, step.success, step.summary, step.detail), (true, true, 'Bursa Yapbozu · 1:24', '1:24'));
      expect(store.readJson('user.game.tour.2026-12-16'), {
        'v': 1,
        'games': [GameIds.puzzle, GameIds.groups, GameIds.older],
        'done': {
          GameIds.puzzle: {'success': true, 'summary': 'Bursa Yapbozu · 1:24'},
        },
      });
      expect(DailyTourController.keyPrefix, startsWith('user.'), reason: 'çıkışta silinir');
    });

    test('turda olmayan günlük oyun da "bugün oynandı" olur, turu değiştirmez', () async {
      await c.markFinished(GameIds.dailyWord, fin('Günün Kelimesi · 4/6'));
      expect(c.playedToday(GameIds.dailyWord), isTrue);
      expect(c.playedToday(GameIds.whereIsIt), isFalse);
      expect(c.today!.doneCount, 0);
      expect(c.nextAfter(GameIds.dailyWord), isNull, reason: 'turda değil');
    });

    test('sıradaki: sonraki bitmemiş adım, sonda baştan; tur bitince yok', () async {
      expect(c.nextAfter(GameIds.puzzle), GameIds.groups);
      await c.markFinished(GameIds.older, fin('Hangisi Daha Eski? · 6 seri'));
      expect(c.nextAfter(GameIds.older), GameIds.puzzle, reason: 'son adım derin bağlantıyla bitti → baştaki adım');
      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      expect(c.nextAfter(GameIds.puzzle), GameIds.groups);
      await c.markFinished(GameIds.groups, fin('Dörtlü Bul · 4 hata', success: false));
      expect(c.complete, isTrue);
      expect(c.nextAfter(GameIds.groups), isNull);
    });

    test('kutlama bir kez: tur bitince istenir, işaretlenince bir daha istenmez', () async {
      expect(c.shouldCelebrate, isFalse);
      for (final id in [GameIds.puzzle, GameIds.groups, GameIds.older]) {
        await c.markFinished(id, fin('x · 1'));
      }
      expect(c.shouldCelebrate, isTrue);
      await c.markCelebrated();
      expect(c.shouldCelebrate, isFalse);
      expect(c.complete, isTrue);
    });

    test('gün değişince yeni tur: adımlar boş, yeni günün oyunları', () async {
      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      expect(c.today!.doneCount, 1);
      now = DateTime(2026, 12, 17, 0, 0, 5);
      final tour = c.today!;
      expect(tour.day, '2026-12-17');
      expect(tour.steps.map((s) => s.gameId), [GameIds.dailyWord, GameIds.whereIsIt, GameIds.puzzle]);
      expect(tour.doneCount, 0);
      expect(c.playedToday(GameIds.puzzle), isFalse);
      await c.markFinished(GameIds.dailyWord, fin('Günün Kelimesi · 3/6'));
      expect(store.readJson('user.game.tour.2026-12-17')!['done'], contains(GameIds.dailyWord));
      expect(store.readJson('user.game.tour.2026-12-16')!['done'], isNot(contains(GameIds.dailyWord)));
    });

    test('panelden gün içinde kapatılan / açılan oyun: bitirilen adım turda kalır, tur kayıttan kurulur', () async {
      const all = [
        ...catalog,
        Game(id: GameIds.wordSearch, title: 'Kelime Avı', kind: GameKind.wordSearch),
      ];
      List<Game> without(List<String> closed) => [for (final g in catalog) if (!closed.contains(g.id)) g];
      List<String> steps() => [for (final s in c.today!.steps) s.gameId];
      expect(steps(), [GameIds.puzzle, GameIds.groups, GameIds.older]);

      // Kayıt yokken tur katalogdan: Yapboz kapanınca bugünün seçimi değişir (henüz oynanmadı).
      await c.load(without([GameIds.puzzle]));
      expect(steps(), DailyTourController.pick(wed, DailyTourController.availableIn(without([GameIds.puzzle]))));
      await c.load(catalog);

      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      // Yapboz kapandı: bitirilen adım turda kalır, tur aynı.
      await c.load(without([GameIds.puzzle]));
      var tour = c.today!;
      expect(steps(), [GameIds.puzzle, GameIds.groups, GameIds.older]);
      expect((tour.steps.first.finished, tour.steps.first.success, tour.doneCount), (true, true, 1));
      // Yeni oyun açıldı: tur değişmez.
      await c.load(all);
      expect(steps(), [GameIds.puzzle, GameIds.groups, GameIds.older]);

      // Bitmemiş oyun kapandı: oynanamaz, turdan düşer (günü kilitlemez); yeniden açılınca geri gelir.
      await c.load(without([GameIds.older]));
      expect(steps(), [GameIds.puzzle, GameIds.groups]);
      await c.load(catalog);
      expect(steps(), [GameIds.puzzle, GameIds.groups, GameIds.older]);

      // Kapalıyken kalan adımlar bitti: tur tamam ve hatasız; kutlamada turun son hâli yazılır, ertesi gün şeritte hatasız.
      await c.load(without([GameIds.older]));
      await c.markFinished(GameIds.groups, fin('Dörtlü Bul · 1 hata'));
      tour = c.today!;
      expect((tour.complete, tour.perfect), (true, true));
      await c.markCelebrated();
      expect(store.readJson(DailyTourController.keyOf(wed))!['games'], [GameIds.puzzle, GameIds.groups]);
      now = DateTime(2026, 12, 17, 9);
      await c.load(catalog);
      expect(c.week.days[2].state, TourDayState.perfect);
    });

    test('katalog yüklenmeden (derin bağlantı) yazılan oyunlar geçici: katalog gelince tur katalogdan, sonra kesinleşir', () async {
      final fresh = DailyTourController(store, clock: () => now);
      String key() => DailyTourController.keyOf(wed);
      // Havuzun tamamıyla: 349*3 % 8 = 7 → Mini Sudoku, Günün Kelimesi, Nerede Bu?
      expect(fresh.today!.steps.map((s) => s.gameId), [GameIds.sudoku, GameIds.dailyWord, GameIds.whereIsIt]);
      await fresh.markFinished(GameIds.groups, fin('Dörtlü Bul · 1 hata'));
      expect(store.readJson(key()), containsPair('fromPool', true));
      expect(store.readJson(key())!['games'], [GameIds.sudoku, GameIds.dailyWord, GameIds.whereIsIt]);
      await fresh.markFinished(GameIds.dailyWord, fin('Günün Kelimesi · 4/6'));
      expect(store.readJson(key())!['games'], [GameIds.sudoku, GameIds.dailyWord, GameIds.whereIsIt], reason: 'katalogsuz liste kalır');

      await fresh.load(catalog);
      expect(fresh.today!.steps.map((s) => (s.gameId, s.finished)), [(GameIds.puzzle, false), (GameIds.groups, true), (GameIds.older, false)]);
      await fresh.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      expect(store.readJson(key()), isNot(contains('fromPool')));
      expect(store.readJson(key())!['games'], [GameIds.puzzle, GameIds.groups, GameIds.older]);
      // Artık kesin: Yapboz kapansa da tur aynı.
      await fresh.load([for (final g in catalog) if (g.id != GameIds.puzzle) g]);
      expect(fresh.today!.steps.map((s) => s.gameId), [GameIds.puzzle, GameIds.groups, GameIds.older]);
    });

    test('kayıt dışarıdan silinince (çıkış) tur baştan', () async {
      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      expect(c.today!.doneCount, 1);
      await store.clearApiCache();
      expect(c.today!.doneCount, 0);
    });

    test('bozuk kayıt hata vermez', () async {
      await store.writeString('user.game.tour.2026-12-16', 'bozuk');
      expect(c.today!.doneCount, 0);
      await store.writeJson('user.game.tour.2026-12-16', {
        'done': {GameIds.puzzle: 'evet', GameIds.groups: {'success': 'olur', 'summary': 3}, 'yabanci': {'success': true}},
      });
      final tour = c.today!;
      expect(tour.steps[0].finished && !tour.steps[0].success, isTrue);
      expect(tour.steps[1].finished && tour.steps[1].summary == null, isTrue);
      await c.markFinished(GameIds.older, fin('Hangisi Daha Eski? · 5 seri'));
      expect(c.complete, isTrue);
    });

    test('paylaşım: başlık, kazanılan 🟩 özetle, kaybedilen 🟥 yalnız adla, bitmeyen ⬜; cevap yok', () async {
      String name(String id) => catalog.firstWhere((g) => g.id == id).title;
      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      expect(
        c.shareText(title: 'Bursa Günün Turu · 16 Aralık', gameName: name),
        'Bursa Günün Turu · 16 Aralık\n🟩 Bursa Yapbozu · 1:24\n⬜ Dörtlü Bul\n⬜ Hangisi Daha Eski?\n',
      );
      await c.markFinished(GameIds.groups, fin('Dörtlü Bul · 4 hata', success: false));
      await c.markFinished(GameIds.older, const GameFinish(sessionId: 'o', durationMs: 1));
      expect(
        c.shareText(title: 'Bursa Günün Turu · 16 Aralık', gameName: name),
        'Bursa Günün Turu · 16 Aralık\n🟩 Bursa Yapbozu · 1:24\n🟥 Dörtlü Bul\n🟩 Hangisi Daha Eski?\n',
      );
      expect(c.shareText(title: 'Bursa Daily Tour · December 16', gameName: (id) => 'EN $id').split('\n')[1], '🟩 EN ${GameIds.puzzle} · 1:24',
          reason: 'özetteki Türkçe ad yerelleştirilmiş adla değişir');
    });

    test('yüklemede bu haftadan önceki kayıtlar silinir; haftanın günleri (şerit ve bonus için) ve başka anahtarlar kalır', () async {
      for (final d in ['2026-12-16', '2026-12-15', '2026-12-14', '2026-12-13', '2026-11-20']) {
        await store.writeJson('user.game.tour.$d', {'done': <String, dynamic>{}});
      }
      await store.writeJson('user.game.puzzle.2026-12-13', {'x': 1});
      await c.load(catalog);
      expect(store.readString('user.game.tour.2026-12-13'), isNull, reason: 'geçen haftanın pazarı');
      expect(store.readString('user.game.tour.2026-11-20'), isNull);
      for (final d in ['2026-12-16', '2026-12-15', '2026-12-14']) {
        expect(store.readString('user.game.tour.$d'), isNotNull, reason: d);
      }
      expect(store.readString('user.game.puzzle.2026-12-13'), isNotNull);

      // Pazartesi açılışta önceki günlerin hepsi geçen haftanın.
      now = DateTime(2026, 12, 21, 9);
      await c.load(catalog);
      expect(store.readString('user.game.tour.2026-12-16'), isNull);
    });
  });

  group('Tur puanı', () {
    late CacheStore store;
    late DateTime now;
    late DailyTourController c;
    const rules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = await CacheStore.create();
      now = wed;
      c = DailyTourController(store, clock: () => now);
      await c.load(catalog);
    });

    DateTime d(int day) => DateTime(2026, 12, day);

    /// Geçmiş günün kaydı: [won] kazanılan, [lost] kaybedilen oyunlar; [games] verilirse günün tur oyunları.
    Future<void> day(int day, {List<String> won = const [], List<String> lost = const [], List<String>? games, Map<String, dynamic>? claim}) =>
        store.writeJson(DailyTourController.keyOf(d(day)), {
          'v': 1,
          'games': ?games,
          'done': {
            for (final id in won) id: {'success': true},
            for (final id in lost) id: {'success': false},
          },
          'claim': ?claim,
        });

    /// Bugünün turunu bitir; [lose] kaybedilir.
    Future<void> play({String? lose}) async {
      for (final s in c.today!.steps) {
        await c.markFinished(s.gameId, fin('${s.gameId} · 1', success: s.gameId != lose));
      }
    }

    test('hatasız tur: doğru sayısı, kayıp ve hatasız', () async {
      var t = c.today!;
      expect((t.correctCount, t.lost, t.perfect), (0, false, false));
      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24'));
      await c.markFinished(GameIds.groups, fin('Dörtlü Bul · 4 hata', success: false));
      t = c.today!;
      expect((t.correctCount, t.lost, t.perfect, t.complete), (1, true, false, false), reason: 'kayıp tur sürerken de bilinir');
      await c.markFinished(GameIds.older, fin('Hangisi Daha Eski? · 6 seri'));
      t = c.today!;
      expect((t.correctCount, t.lost, t.perfect, t.complete), (2, true, false, true), reason: 'bitti ama hatasız değil');

      now = d(17).add(const Duration(hours: 10));
      await play();
      t = c.today!;
      expect((t.correctCount, t.lost, t.perfect), (3, false, true));
    });

    test('hafta pazartesi başlar: bugün, gelecek ve oynanmamış geçmiş günler', () {
      final w = c.week;
      expect(w.days.map((x) => x.date), [for (var i = 14; i <= 20; i++) d(i)]);
      expect(w.days.map((x) => x.isToday), [false, false, true, false, false, false, false]);
      expect(w.days.map((x) => x.state), [
        TourDayState.empty,
        TourDayState.empty,
        TourDayState.open,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
      ]);
      expect((w.perfectCount, w.bonusEarned, w.bonusReachable), (0, false, false), reason: 'iki gün kaçtı');

      now = DateTime(2026, 12, 14, 0, 1);
      expect((c.week.days.first.date, c.week.days.first.isToday), (d(14), true), reason: 'pazartesi kendi haftası');
      expect(c.week.bonusReachable, isTrue, reason: 'pazartesi her şey açık');
      now = DateTime(2026, 12, 20, 23, 59);
      expect((c.week.days.first.date, c.week.days.last.isToday), (d(14), true), reason: 'pazar haftanın son günü');
      now = DateTime(2026, 12, 21, 0, 1);
      expect(c.week.days.first.date, d(21), reason: 'yeni hafta');
    });

    test('geçmiş gün kayıttaki oyunlarla, yoksa günün seçimiyle değerlendirilir; bugün kayıpta kaçtı', () async {
      // Pazartesinin seçimi bu katalogda Nerede Bu?, Yapboz, Dörtlü Bul; kayıttaki oyunlar ise başka (katalog değişmiş).
      expect(DailyTourController.pick(d(14), DailyTourController.availableIn(catalog)), [GameIds.whereIsIt, GameIds.puzzle, GameIds.groups]);
      await day(14, games: [GameIds.dailyWord, GameIds.whereIsIt, GameIds.older], won: [GameIds.dailyWord, GameIds.whereIsIt, GameIds.older]);
      // Salı: kayıtta oyun yok → günün seçimi (Hangisi Daha Eski?, Günün Kelimesi, Nerede Bu?); biri kaybedildi.
      final tue = DailyTourController.pick(d(15), DailyTourController.availableIn(catalog));
      await day(15, won: tue.take(2).toList(), lost: [tue.last]);
      var w = c.week;
      expect(w.days.take(3).map((x) => x.state), [TourDayState.perfect, TourDayState.missed, TourDayState.open]);

      await c.markFinished(GameIds.puzzle, fin('Bursa Yapbozu · 1:24', success: false));
      expect(c.week.days[2].state, TourDayState.missed, reason: 'bugün bir oyun kaybedildi: tur sürse de kaçtı');

      // Salı yalnız turda olmayan oyun oynandıysa tur oynanmamış sayılır; yarım kalan tur kaçmış.
      final outside = DailyTourController.availableIn(catalog).firstWhere((id) => !tue.contains(id));
      await day(15, won: [outside]);
      expect(c.week.days[1].state, TourDayState.empty);
      await day(15, won: [tue.first]);
      expect(c.week.days[1].state, TourDayState.missed);

      now = d(16).add(const Duration(hours: 23));
      w = c.week;
      expect(w.perfectCount, 1);
    });

    test('bugün hatasızsa şeritte hatasız; bonus için 7/7 gerekir', () async {
      await play();
      final w = c.week;
      expect(w.days[2].state, TourDayState.perfect);
      expect((w.perfectCount, w.bonusEarned), (1, false));
      expect(TourWeek.bonusDays, 7);
    });

    test('günlük tur puanı: hatasız tur + kural + sonuç yok; sonuç güne yazılınca bir daha istenmez', () async {
      await play(lose: GameIds.groups);
      c.rules = rules;
      expect(c.dailyClaimDue, isFalse, reason: 'kayıp var');

      now = d(17).add(const Duration(hours: 10));
      c.rules = TourRewardRules.none;
      await c.markFinished(c.today!.steps.first.gameId, fin('x · 1'));
      c.rules = rules;
      expect(c.dailyClaimDue, isFalse, reason: 'tur bitmedi');
      await play();
      expect(c.dailyClaimDue, isTrue);
      c.rules = const TourRewardRules(weekly: TourRewardRule(amount: 95));
      expect(c.dailyClaimDue, isFalse, reason: 'günlük kural yok');
      c.rules = rules;

      var notified = 0;
      c.addListener(() => notified++);
      await c.saveClaim(TourRewardKind.daily, const GameScoreResult(awarded: 15));
      expect((c.dailyClaimDue, c.claim.daily, c.claim.awarded, notified), (false, const GameScoreResult(awarded: 15), 15, 1));
      expect((store.readJson('user.game.tour.2026-12-17')!['claim'] as Map)['daily'], containsPair('awarded', 15));
      expect(store.readJson('user.game.tour.2026-12-17')!['done'], hasLength(3), reason: 'bitiş kaydı korunur');
    });

    test('bozuk puan sonucu hata vermez: istenmemiş sayılır', () async {
      c.rules = rules;
      await play();
      await store.writeJson('user.game.tour.2026-12-16', {
        ...store.readJson('user.game.tour.2026-12-16')!,
        'claim': {
          'daily': {'awarded': 'çok'},
          'weekly': 'evet',
        },
      });
      expect((c.claim.daily, c.claim.weekly, c.dailyClaimDue), (null, null, true));
    });

    test('kural değişince bildirir, aynı kural bildirmez', () {
      var notified = 0;
      c.addListener(() => notified++);
      c.rules = rules;
      c.rules = const TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));
      expect((c.rules, notified), (rules, 1));
      c.rules = TourRewardRules.none;
      expect(notified, 2);
    });

    group('haftalık bonus (pazar, 2026-12-20)', () {
      const games = [GameIds.puzzle, GameIds.groups, GameIds.older];

      setUp(() async {
        now = DateTime(2026, 12, 20, 10);
        c.rules = rules;
        for (var i = 14; i <= 19; i++) {
          await day(i, games: games, won: games);
        }
      });

      test('7 günün hepsi hatasız ve bugün de bitti: istenir; sonuç yazılınca istenmez', () async {
        expect(c.weeklyClaimDue, isFalse, reason: 'bugün henüz bitmedi');
        expect(c.week.bonusReachable, isTrue);
        await play();
        final w = c.week;
        expect((w.perfectCount, w.bonusEarned), (7, true));
        expect(c.weeklyClaimDue, isTrue);
        c.rules = const TourRewardRules(daily: TourRewardRule(amount: 15));
        expect(c.weeklyClaimDue, isFalse, reason: 'haftalık kural yok');
        c.rules = rules;
        await c.saveClaim(TourRewardKind.weekly, const GameScoreResult(awarded: 95));
        expect((c.weeklyClaimDue, c.claim.weekly!.awarded), (false, 95));
        expect(c.dailyClaimDue, isTrue, reason: 'günlük ayrı istenir');
      });

      test('bir gün kaçtıysa bonus yok', () async {
        await day(17, games: games, won: games.take(2).toList(), lost: [games.last]);
        await play();
        expect((c.week.perfectCount, c.week.bonusReachable, c.weeklyClaimDue), (6, false, false));
      });

      test('bu hafta başka günde bonus sonucu varsa yeniden istenmez', () async {
        await day(18, games: games, won: games, claim: {'weekly': const GameScoreResult(alreadyClaimed: true).toJson()});
        await play();
        expect(c.week.bonusEarned, isTrue);
        expect(c.weeklyClaimDue, isFalse);
      });
    });

    test('"giriş yap" sonucu yalnız bellekte: kayda yazılmaz, gün değişince ya da girişte düşer', () async {
      c.rules = rules;
      await play();
      var notified = 0;
      c.addListener(() => notified++);
      await c.saveClaim(TourRewardKind.daily, const GameScoreResult(signInRequired: true));
      expect((c.claim.daily!.signInRequired, c.dailyClaimDue, notified), (true, false, 1));
      expect(store.readJson('user.game.tour.2026-12-16'), isNot(contains('claim')));

      c.clearSignInRequired();
      expect((c.claim.daily, c.dailyClaimDue, notified), (null, true, 2));
      c.clearSignInRequired();
      expect(notified, 2, reason: 'düşecek sonuç yoksa bildirmez');

      await c.saveClaim(TourRewardKind.daily, const GameScoreResult(signInRequired: true));
      now = d(17).add(const Duration(hours: 1));
      expect(c.claim.daily, isNull, reason: 'yeni gün');
    });
  });
  group('Tekrar koruması', () {
    late CacheStore store;
    late DateTime now;
    late DailyTourController c;
    late GameSeenStore seen;
    const rules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));
    // Çarşambanın turu (bu katalogda): Yapboz, Dörtlü Bul, Hangisi Daha Eski?
    const games = [GameIds.puzzle, GameIds.groups, GameIds.older];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = await CacheStore.create();
      now = wed;
      c = DailyTourController(store, clock: () => now);
      seen = GameSeenStore(store);
      await c.load(catalog);
    });

    DateTime d(int day, [int hour = 10]) => DateTime(2026, 12, day, hour);
    GameFinish keyed(String key, {bool success = true}) =>
        GameFinish(sessionId: key, durationMs: 1, success: success, summary: 'x · 1', contentKey: key);

    /// Bugünün turunu bitir; [keys] adımların içerik anahtarları (null: anahtarsız).
    Future<void> play(List<String?> keys) async {
      for (final (i, s) in c.today!.steps.indexed) {
        await c.markFinished(s.gameId, GameFinish(sessionId: '$i', durationMs: 1, contentKey: keys[i]));
      }
    }

    test('önceki bir günde doğru çözülen içerik bugün gelirse adım tekrar: tur hatasız ama puansız', () async {
      now = d(15);
      await c.markFinished(GameIds.groups, keyed('A|B|C|D'));
      now = wed;
      await play(['YAPBOZ', 'A|B|C|D', null]);
      final t = c.today!;
      expect(t.steps.map((s) => s.repeat), [false, true, false]);
      expect((t.perfect, t.hasRepeat, t.rewardable), (true, true, false));
      expect((store.readJson(DailyTourController.keyOf(wed))!['done'] as Map)[GameIds.groups], {'success': true, 'repeat': true});
      expect((store.readJson(DailyTourController.keyOf(wed))!['done'] as Map)[GameIds.puzzle], isNot(contains('repeat')));
      expect(seen.firstSolvedDay(GameIds.groups, 'A|B|C|D'), dayNumberOf(d(15)), reason: 'ilk tarih korunur');
      expect(seen.firstSolvedDay(GameIds.puzzle, 'YAPBOZ'), dayNumberOf(wed));
    });

    test('aynı gün yeniden çözülen içerik tekrar değil; anahtar oyun başına', () async {
      // Turda olmayan oyunda (Günün Kelimesi) bugün çözüldü; aynı anahtar bugün turdaki oyunda da tekrar sayılmaz.
      await seen.add(GameIds.puzzle, 'P', DateTime(2026, 12, 16, 8));
      await c.markFinished(GameIds.dailyWord, keyed('KALEM'));
      await play(['P', 'KALEM', 'KALEM']);
      expect(c.today!.hasRepeat, isFalse);
      expect(c.today!.rewardable, isTrue);
    });

    test('başarısız çözüm kaydedilmez; bugün kaybedilen tekrar içerik tekrar sayılmaz (kayıp)', () async {
      now = d(14);
      await c.markFinished(GameIds.groups, keyed('G', success: false));
      expect(seen.firstSolvedDay(GameIds.groups, 'G'), isNull);
      await c.markFinished(GameIds.older, keyed('O'));
      now = wed;
      await play(['P', 'G', null]);
      expect(c.today!.hasRepeat, isFalse, reason: 'G daha önce yalnız kaybedilmişti');

      now = d(17);
      final first = c.today!.steps.first.gameId;
      await seen.add(first, 'ESKI', d(10));
      await c.markFinished(first, keyed('ESKI', success: false));
      expect((c.today!.steps.first.repeat, c.today!.hasRepeat, c.today!.lost), (false, false, true));
    });

    test('anahtar yoksa (null, boş) tekrar yok ve kayıt açılmaz', () async {
      await c.markFinished(GameIds.puzzle, const GameFinish(sessionId: 'p', durationMs: 1));
      await c.markFinished(GameIds.groups, keyed('   '));
      expect(store.readString(GameSeenStore.keyOf(GameIds.puzzle)), isNull);
      expect(store.readString(GameSeenStore.keyOf(GameIds.groups)), isNull);
      expect(c.today!.hasRepeat, isFalse);
    });

    test('aynı gün ikinci bitiş ilk sonucu değiştirmez ama doğru çözülen anahtarı kaydeder', () async {
      await c.markFinished(GameIds.puzzle, keyed('P', success: false));
      await seen.add(GameIds.puzzle, 'Q', d(10));
      await c.markFinished(GameIds.puzzle, keyed('Q'));
      final step = c.today!.steps.first;
      expect((step.success, step.repeat), (false, false), reason: 'ilk sonuç kalır');
      await c.markFinished(GameIds.puzzle, keyed('P'));
      expect(seen.firstSolvedDay(GameIds.puzzle, 'P'), dayNumberOf(wed));
      expect(c.today!.steps.first.success, isFalse);
    });

    test('yüklemede 365 günden eski çözümler silinir', () async {
      await seen.add(GameIds.dailyWord, 'ESKI', DateTime(2025, 12, 1));
      await seen.add(GameIds.dailyWord, 'YENI', DateTime(2026, 6, 1));
      await c.load(catalog);
      expect(seen.firstSolvedDay(GameIds.dailyWord, 'ESKI'), isNull);
      expect(seen.firstSolvedDay(GameIds.dailyWord, 'YENI'), isNotNull);
    });

    test('tur puanı: tekrarlı günde günlük ve haftalık puan istenmez', () async {
      c.rules = rules;
      await seen.add(GameIds.older, 'O', d(1));
      await play(['P', 'G', 'O']);
      expect((c.today!.perfect, c.dailyClaimDue), (true, false));

      // Pazar: haftanın 6 günü hatasız, bugün tekrar → bonus da yok.
      now = d(20);
      for (var i = 14; i <= 19; i++) {
        await store.writeJson(DailyTourController.keyOf(d(i)), {
          'v': 1,
          'games': games,
          'done': {for (final id in games) id: {'success': true}},
        });
      }
      await seen.add(c.today!.steps.last.gameId, 'ESKI', d(1));
      await play(['A', 'B', 'ESKI']);
      expect((c.today!.perfect, c.today!.rewardable, c.dailyClaimDue, c.weeklyClaimDue), (true, false, false, false));
      expect((c.week.perfectCount, c.week.bonusEarned), (6, false));
    });

    test('hafta şeridi: tekrarlı gün ayrı durum, hatasız sayılmaz; kayıp önce gelir; geçmiş gün kayıttan', () async {
      c.rules = rules;
      // Pazartesi hatasız, salı tekrarlı (kayıttan).
      await store.writeJson(DailyTourController.keyOf(d(14)), {
        'v': 1,
        'games': games,
        'done': {for (final id in games) id: {'success': true}},
      });
      await store.writeJson(DailyTourController.keyOf(d(15)), {
        'v': 1,
        'games': games,
        'done': {
          GameIds.puzzle: {'success': true},
          GameIds.groups: {'success': true, 'repeat': true},
          GameIds.older: {'success': true},
        },
      });
      var w = c.week;
      expect(w.days.take(3).map((x) => x.state), [TourDayState.perfect, TourDayState.repeat, TourDayState.open]);
      expect((w.perfectCount, w.bonusReachable), (1, false), reason: 'tekrarlı gün bonusu kaçırır');

      // Bugün tur sürerken tekrar: şeritte hemen tekrar (kayıp gibi).
      await seen.add(GameIds.puzzle, 'P', d(10));
      await c.markFinished(GameIds.puzzle, keyed('P'));
      expect(c.week.days[2].state, TourDayState.repeat);
      // Kayıp da gelince gün kaçtı.
      await c.markFinished(GameIds.groups, keyed('G', success: false));
      expect(c.week.days[2].state, TourDayState.missed);

      // Geçmiş günde tekrar + kayıp → kaçtı; yarım kalan tekrarlı gün → kaçtı.
      await store.writeJson(DailyTourController.keyOf(d(15)), {
        'v': 1,
        'games': games,
        'done': {
          GameIds.puzzle: {'success': false},
          GameIds.groups: {'success': true, 'repeat': true},
          GameIds.older: {'success': true},
        },
      });
      expect(c.week.days[1].state, TourDayState.missed);
      await store.writeJson(DailyTourController.keyOf(d(15)), {
        'v': 1,
        'games': games,
        'done': {
          GameIds.groups: {'success': true, 'repeat': true},
        },
      });
      expect(c.week.days[1].state, TourDayState.missed);

      // Bugün hepsi doğru, biri tekrar → tekrar.
      now = d(17);
      await seen.add(c.today!.steps[1].gameId, 'ESKI', d(2));
      await play(['X', 'ESKI', 'Y']);
      w = c.week;
      expect(w.days[3].state, TourDayState.repeat);
      expect(w.days[3].isToday, isTrue);
      expect((w.perfectCount, w.bonusEarned, w.bonusReachable), (1, false, false));
    });

    test('bozuk tekrar alanı tekrar sayılmaz', () async {
      await store.writeJson(DailyTourController.keyOf(wed), {
        'v': 1,
        'done': {
          GameIds.puzzle: {'success': true, 'repeat': 'evet'},
        },
      });
      expect(c.today!.steps.first.repeat, isFalse);
    });
  });
}
