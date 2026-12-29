import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_card_info.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_category.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/hub_sections.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/opened_games.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Oyunlar sayfasının ızgara kuralları: kategori eşlemesi, süzgeç, boş durumun nedeni, özet sayıları, kart metinleri.
void main() {
  final tr = lookupAppLocalizations(const Locale('tr'));
  final en = lookupAppLocalizations(const Locale('en'));

  Game g(String id, GameKind kind, {int reward = 0}) => Game(id: id, title: id, kind: kind, reward: reward);
  final catalog = [
    g(GameIds.dailyWord, GameKind.dailyWord, reward: 100),
    g(GameIds.whereIsIt, GameKind.whereIsIt),
    g(GameIds.puzzle, GameKind.puzzle),
    g(GameIds.groups, GameKind.groups),
    g(GameIds.older, GameKind.older),
    g(GameIds.wordSearch, GameKind.wordSearch),
    g(GameIds.target, GameKind.target),
    g(GameIds.sudoku, GameKind.sudoku),
    g(GameIds.speedTap, GameKind.speedTap),
    g(GameIds.mathSprint, GameKind.mathSprint),
    g(GameIds.memory, GameKind.memory),
    g(GameIds.merge2048, GameKind.merge2048),
    g(GameIds.chess, GameKind.chess),
    g('game-yakinda', GameKind.other),
  ];
  bool playable(Game game) => game.kind != GameKind.other;
  List<String> ids(GameHubSections s) => [for (final x in s.games) x.id];

  group('kategoriler', () {
    test('Kelime, Zekâ, Hız, Bursa eşlemesi; bilinmeyen kategorisiz', () {
      expect([
        for (final k in [GameKind.dailyWord, GameKind.groups, GameKind.wordSearch]) GameCategory.of(k),
      ], everyElement(GameCategory.word));
      expect(GameCategory.of(GameKind.target), GameCategory.brain);
      expect(GameCategory.of(GameKind.sudoku), GameCategory.brain);
      expect(GameCategory.of(GameKind.merge2048), GameCategory.brain);
      expect(GameCategory.of(GameKind.chess), GameCategory.brain);
      expect(GameCategory.of(GameKind.speedTap), GameCategory.speed);
      expect(GameCategory.of(GameKind.mathSprint), GameCategory.speed);
      for (final k in [GameKind.whereIsIt, GameKind.older, GameKind.puzzle, GameKind.memory]) {
        expect(GameCategory.of(k), GameCategory.bursa, reason: '$k');
      }
      expect(GameCategory.of(GameKind.other), isNull);
      expect([for (final c in GameCategory.values) c.label(tr)], ['Kelime', 'Zekâ', 'Hız', 'Bursa']);
    });

    test('günlük / sınırsız / yeni', () {
      final daily = [
        for (final k in GameKind.values)
          if (GameKindInfo.isDaily(k)) k,
      ];
      expect(daily, [
        GameKind.whereIsIt,
        GameKind.dailyWord,
        GameKind.puzzle,
        GameKind.groups,
        GameKind.older,
        GameKind.wordSearch,
        GameKind.target,
        GameKind.sudoku,
      ]);
      expect(
        [
          for (final k in GameKind.values)
            if (GameKindInfo.isUnlimited(k)) k,
        ],
        [GameKind.memory, GameKind.speedTap, GameKind.mathSprint, GameKind.merge2048, GameKind.chess],
      );
      expect(
        DailyTourController.pool.every((id) => GameKindInfo.isDaily(catalog.firstWhere((x) => x.id == id).kind)),
        isTrue,
      );
    });
  });

  group('GameHubSections', () {
    final tour = DailyTour(
      date: DateTime(2026, 12, 16),
      steps: const [
        TourStep(gameId: GameIds.sudoku),
        TourStep(gameId: GameIds.target),
        TourStep(gameId: GameIds.dailyWord),
      ],
    );

    test('Tümü: oynanabilir ve turda olmayanlar, katalog sırasıyla; süzgeçte katalogdaki kategoriler', () {
      final s = GameHubSections.of(catalog, playable: playable, tour: tour);
      expect(ids(s), [
        GameIds.whereIsIt,
        GameIds.puzzle,
        GameIds.groups,
        GameIds.older,
        GameIds.wordSearch,
        GameIds.speedTap,
        GameIds.mathSprint,
        GameIds.memory,
        GameIds.merge2048,
        GameIds.chess,
      ]);
      expect(s.categories, GameCategory.values);
      expect(s.category, isNull);
      expect(s.showFilter, isTrue);
      expect(s.emptyBecauseTour, isFalse);
    });

    test('kategori seçilince yalnız o kategori; hepsi turdaysa boş ve nedeni tur', () {
      expect(ids(GameHubSections.of(catalog, playable: playable, tour: tour, category: GameCategory.word)), [
        GameIds.groups,
        GameIds.wordSearch,
      ]);
      expect(ids(GameHubSections.of(catalog, playable: playable, tour: tour, category: GameCategory.speed)), [
        GameIds.speedTap,
        GameIds.mathSprint,
      ]);
      expect(ids(GameHubSections.of(catalog, playable: playable, tour: tour, category: GameCategory.brain)), [
        GameIds.merge2048,
        GameIds.chess,
      ]);
      // Zekâ'dan yalnız turdaki ikisi katalogdayken.
      final brain = GameHubSections.of(catalog.take(11).toList(), playable: playable, tour: tour, category: GameCategory.brain);
      expect(brain.games, isEmpty);
      expect(brain.emptyBecauseTour, isTrue);
      expect(brain.hasOthers, isTrue, reason: 'başlık ve süzgeç kalır');
    });

    test('katalogda olmayan kategori süzgeçte yok, seçiliyse Tümü olur; tek kategoride süzgeç gizli', () {
      final small = [catalog[0], catalog[3], catalog[10]];
      final s = GameHubSections.of(small, playable: playable, category: GameCategory.speed);
      expect(s.categories, [GameCategory.word, GameCategory.bursa]);
      expect(s.category, isNull);
      expect(ids(s), [GameIds.dailyWord, GameIds.groups, GameIds.memory]);
      final memoryOnly = GameHubSections.of([catalog[10]], playable: playable);
      expect(memoryOnly.showFilter, isFalse);
    });

    test('her şey turdaysa bölüm yok', () {
      final s = GameHubSections.of([catalog[7], catalog[6], catalog[0]], playable: playable, tour: tour);
      expect(s.hasOthers, isFalse);
      expect(s.showFilter, isFalse);
    });
  });

  test('özet sayıları yalnız kayıtlardan: bugün oynanan farklı oyun ve rekor sayısı', () {
    final now = DateTime(2026, 12, 16, 10);
    final records = {
      GameIds.speedTap: const GameRecord(best: 18420, plays: 3, lastDay: '2026-12-16', lowerIsBetter: true),
      GameIds.mathSprint: const GameRecord(best: 32, plays: 1, lastDay: '2026-12-15'),
    };
    final stats = GameHubStats.of(
      catalog,
      playedToday: (id) => id == GameIds.dailyWord || id == GameIds.groups,
      recordOf: (id) => records[id],
      now: now,
    );
    expect(stats.playedToday, 3);
    expect(stats.records, 2);
    records[GameIds.chess] = const GameRecord(best: 0, plays: 2, lastDay: '2026-12-15');
    expect(
      GameHubStats.of(catalog, playedToday: (_) => false, recordOf: (id) => records[id], now: now).records,
      2,
      reason: 'kazanılmamış satranç rekor değil',
    );
    final none = GameHubStats.of(catalog, playedToday: (_) => false, recordOf: (_) => null, now: now);
    expect((none.playedToday, none.records), (0, 0));
  });

  group('kart metinleri', () {
    const speed = GameRecord(best: 18420, plays: 3, lowerIsBetter: true);
    const math = GameRecord(best: 32, plays: 2);

    test('rekor: Hızlı Parmak saniye (yerel ondalık), Hızlı Hesap doğru sayısı', () {
      expect(GameCardInfo.bestText(tr, catalog[8], speed), 'En iyi 18,42 sn');
      expect(GameCardInfo.bestText(en, catalog[8], speed), 'Best 18.42 s');
      expect(GameCardInfo.bestText(tr, catalog[9], math), 'Rekor 32 doğru');
      expect(GameCardInfo.bestText(tr, catalog[9], null), isNull);
    });

    test('rekor: 2048 puanla, Satranç galibiyet sayısıyla (0 galibiyette yok)', () {
      expect(GameCardInfo.bestText(tr, catalog[11], const GameRecord(best: 12480, plays: 1)), 'Rekor 12.480');
      expect(GameCardInfo.bestText(tr, catalog[12], const GameRecord(best: 3, plays: 5)), '3 galibiyet');
      expect(GameCardInfo.bestText(tr, catalog[12], const GameRecord(best: 0, plays: 5)), isNull);
    });

    test('"Yeni": yalnız yeni oyunlarda, hiç oynanmadıysa, bugün bitmediyse ve açılmadıysa', () {
      expect(GameCardInfo.isNewFor(catalog[5]), isTrue);
      expect(GameCardInfo.isNewFor(catalog[8]), isTrue);
      expect(GameCardInfo.isNewFor(catalog[8], record: speed), isFalse);
      expect(GameCardInfo.isNewFor(catalog[5], playedToday: true), isFalse);
      expect(GameCardInfo.isNewFor(catalog[6], opened: true), isFalse);
      expect(GameCardInfo.isNewFor(catalog[0]), isFalse, reason: 'eski oyun');
    });

    test('ekran okuyucu: ad, kategori, tempo, durum, ödül ve hak', () {
      final word = catalog[0].copyWith(playsPerDay: 1, playsLeft: 1);
      final info = GameCardInfo.of(tr, word, playedToday: true);
      expect(info.semanticLabel(tr), 'Günün Kelimesi, Kelime, Günlük, Bugün oynandı, +100 BUAN, Bugün 1/1 hak');
      final s = GameCardInfo.of(tr, catalog[8], record: speed, isNew: false, playedToday: true);
      expect(
        s.semanticLabel(tr),
        'Hızlı Parmak, Hız, Sınırsız, En iyi 18,42 sn',
        reason: 'sınırsızda "Bugün oynandı" yok',
      );
      expect(GameCardInfo.of(tr, catalog[6], isNew: true).semanticLabel(tr), 'Hedef Sayı, Zekâ, Günlük, Yeni');
    });
  });

  test('açılan oyunlar cihazda kalır (user. önekli)', () async {
    SharedPreferences.setMockInitialValues({});
    final opened = OpenedGames(await CacheStore.create());
    expect(opened.contains(GameIds.target), isFalse);
    await opened.add(GameIds.target);
    await opened.add(GameIds.target);
    expect(opened.contains(GameIds.target), isTrue);
    expect(OpenedGames.key, startsWith('user.'));
  });
}
