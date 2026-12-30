import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_seen_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Oyunların günlük kaydı: bugün biten bulmaca, bugün alınan puan, günün özeti, sıradaki oyun, tekrar koruması, eski
/// kayıtların (kaldırılan Günün Turu'nunkiler dahil) silinmesi.
void main() {
  late CacheStore store;
  late DateTime now;
  late GameDayController day;

  Game g(String id, GameKind kind, {int reward = 5, int? perDay = 1, int left = 1, GamePeriod period = GamePeriod.day}) =>
      Game(id: id, title: id, kind: kind, reward: reward, playsPerDay: perDay, playsLeft: left, period: period);
  final word = g(GameIds.dailyWord, GameKind.dailyWord);
  final groups = g(GameIds.groups, GameKind.groups);
  final tap = g(GameIds.speedTap, GameKind.speedTap);
  final chess = g(GameIds.chess, GameKind.chess);
  GameFinish fin({bool success = true, String? key}) => GameFinish(sessionId: 's', durationMs: 1, success: success, contentKey: key);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    now = DateTime(2026, 12, 30, 10);
    day = GameDayController(store, clock: () => now);
  });

  test('günlük bulmaca bitince bugün oynandı olur (kayıpta da); aynı gün ikinci bitiş ilkini değiştirmez', () async {
    var notified = 0;
    day.addListener(() => notified++);
    expect(day.playedToday(word.id), isFalse);
    await day.markFinished(word.id, fin(success: false));
    expect((day.playedToday(word.id), day.canEarn(word), notified), (true, false, 1));
    await day.markFinished(word.id, fin());
    expect(day.canEarn(word), isFalse, reason: 'bugünkü bulmaca kaybedildi');

    now = DateTime(2026, 12, 31, 0, 1);
    expect((day.playedToday(word.id), day.canEarn(word)), (false, true), reason: 'yeni gün');
  });

  test('sınırsız oyun bugün oynandı sayılmaz: yeniden denenebilir', () async {
    expect(await day.markFinished(tap.id, fin(success: false)), isFalse);
    expect((day.playedToday(tap.id), day.canEarn(tap)), (false, true));
    expect(store.readJson(GameDayController.keyOf(now)), isNull);
  });

  test('puan alınınca o oyun için bugünlük biter, öbür oyunlar etkilenmez; gece yarısı yenilenir', () async {
    await day.markClaimed(tap.id);
    await day.markClaimed(tap.id);
    expect((day.claimedToday(tap.id), day.earnedToday(tap), day.canEarn(tap)), (true, true, false));
    expect((day.earnedToday(chess), day.canEarn(chess)), (false, true));
    expect(store.readJson(GameDayController.keyOf(now))!['claimed'], [tap.id], reason: 'iki kez yazılmaz');
    now = DateTime(2026, 12, 31, 0, 1);
    expect((day.earnedToday(tap), day.canEarn(tap)), (false, true));
  });

  test('puansız oyun kazandırmaz; sınırsız haklı oyun puan alınsa da kazandırır; başka cihazda biten hak alınmış sayılır', () async {
    expect(day.canEarn(tap.copyWith(reward: 0)), isFalse);
    expect(day.earnedToday(tap.copyWith(reward: 0, playsLeft: 0)), isFalse);
    final free = tap.copyWith(playsPerDay: null, playsLeft: 0);
    await day.markClaimed(free.id);
    expect(day.canEarn(free), isTrue);
    final elsewhere = chess.copyWith(playsLeft: 0);
    expect((day.earnedToday(elsewhere), day.canEarn(elsewhere)), (true, false));
    final weekly = chess.copyWith(playsLeft: 0, period: GamePeriod.week);
    expect((day.earnedToday(weekly), day.canEarn(weekly)), (false, false), reason: 'haftalık hak başka gün bitmiş olabilir');
  });

  test('günün özeti: alınan ve toplam; puansız ve hakkı başka gün biten oyun sayılmaz, kaybedilen bulmaca toplamda kalır', () async {
    expect(day.totalsOf([word, groups, tap, chess]), (earned: 0, total: 4, points: 0, maxPoints: 20));
    await day.markClaimed(word.id);
    await day.markFinished(groups.id, fin(success: false));
    final games = [
      word,
      groups,
      tap.copyWith(reward: 10, playsLeft: 0),
      chess.copyWith(playsLeft: 0, period: GamePeriod.week),
      g(GameIds.memory, GameKind.memory, reward: 0, perDay: null),
    ];
    expect(day.totalsOf(games), (earned: 2, total: 3, points: 15, maxPoints: 20));
    expect(day.totalsOf(const []), (earned: 0, total: 0, points: 0, maxPoints: 0));
  });

  test('sıradaki oyun: katalog sırasıyla bu oyundan sonraki, sonda bitince baştan; kalmadıysa yok', () async {
    expect((day.hasRewards, day.nextEarnable(word.id)), (false, null), reason: 'katalog yüklenmedi');
    await day.load([word, groups, tap]);
    expect(day.hasRewards, isTrue);
    expect(day.nextEarnable(word.id)!.id, groups.id);
    expect(day.nextEarnable(tap.id)!.id, word.id);
    await day.markFinished(groups.id, fin(success: false));
    expect(day.nextEarnable(word.id)!.id, tap.id, reason: 'bugün kaybedilen bulmaca atlanır');
    await day.markClaimed(tap.id);
    expect(day.nextEarnable(word.id), isNull, reason: 'yalnız bu oyunun kendisi kaldı');
    expect(day.nextEarnable('bilinmeyen')!.id, word.id);
  });

  group('tekrar koruması', () {
    test('önceki bir günde doğru çözülen bulmaca yeniden gelirse tekrar; aynı gün ve başka oyunda değil', () async {
      expect(await day.markFinished(word.id, fin(key: 'ULUDAG')), isFalse);
      expect(await day.markFinished(word.id, fin(key: 'ULUDAG')), isFalse, reason: 'aynı gün');
      now = DateTime(2026, 12, 31, 9);
      expect(await day.markFinished(groups.id, fin(key: 'ULUDAG')), isFalse, reason: 'başka oyun');
      expect(await day.markFinished(word.id, fin(key: 'ULUDAG')), isTrue);
      expect((day.playedToday(word.id), day.canEarn(word)), (true, false));
      expect(await day.markFinished(word.id, fin(key: 'ULUDAG')), isTrue, reason: 'yeniden gönderimde de tekrar kalır');
    });

    test('kaybedilen ya da anahtarsız bitiş kaydedilmez', () async {
      await day.markFinished(word.id, fin(success: false, key: 'IZNIK'));
      await day.markFinished(groups.id, fin(key: '  '));
      now = DateTime(2026, 12, 31, 9);
      expect(await day.markFinished(word.id, fin(key: 'IZNIK')), isFalse);
      expect(await day.markFinished(groups.id, fin(key: '  ')), isFalse);
    });

    test('yüklemede bir yıldan eski çözümler silinir', () async {
      final seen = GameSeenStore(store);
      await seen.add(word.id, 'ESKI', DateTime(2025, 12, 1));
      await day.load([word]);
      expect(await day.markFinished(word.id, fin(key: 'ESKI')), isFalse);
    });
  });

  test('yüklemede eski günlerin ve kaldırılan turun kayıtları silinir; bugünkü ve başka anahtarlar kalır', () async {
    final yesterday = GameDayController.keyOf(DateTime(2026, 12, 29));
    await store.writeJson(yesterday, {'v': 1});
    await store.writeJson('user.game.tour.2026-12-30', {'v': 1});
    await store.writeJson('user.game.tour.2026-12-22', {'v': 1});
    await store.writeJson('user.game.record.x', {'v': 1});
    await day.markClaimed(word.id);
    await day.load([word]);
    expect(store.readJson(yesterday), isNull);
    expect(store.readJson('user.game.tour.2026-12-30'), isNull);
    expect(store.readJson('user.game.tour.2026-12-22'), isNull);
    expect(store.readJson('user.game.record.x'), isNotNull);
    expect(day.claimedToday(word.id), isTrue);
  });

  test('bozuk kayıt hata vermez', () async {
    await store.writeJson(GameDayController.keyOf(now), {'v': 1, 'done': 'x', 'claimed': {'a': 1}});
    expect((day.playedToday(word.id), day.claimedToday(word.id), day.canEarn(word)), (false, false, true));
    await store.writeJson(GameDayController.keyOf(now), {
      'done': {word.id: 'x', 'game-bilinmeyen': {'success': true}},
      'claimed': [3, tap.id],
    });
    expect((day.playedToday(word.id), day.playedToday('game-bilinmeyen')), (true, false));
    expect(day.claimedToday(tap.id), isTrue);
    await day.markClaimed(word.id);
    expect(day.claimedToday(word.id), isTrue);
  });
}
