import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/day_key.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_seen_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Doğru çözülen içeriklerin kaydı (tekrar koruması): özet, ilk gün, önceki gün / aynı gün, 365 gün temizliği, oyun başına
/// sınır, bozuk kayıt.
void main() {
  late CacheStore store;
  late GameSeenStore seen;
  final wed = DateTime(2026, 12, 16, 10);
  const word = GameIds.dailyWord;
  String key(String gameId) => GameSeenStore.keyOf(gameId);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    seen = GameSeenStore(store);
  });

  test('özet kısa, kararlı ve ayırt edici; anahtar düz yazı saklanmaz', () async {
    final groups = List.generate(16, (i) => 'KELIME$i').join('|');
    expect(GameSeenStore.digest('KALEM'), GameSeenStore.digest('KALEM'));
    expect(GameSeenStore.digest('KALEM'), isNot(GameSeenStore.digest('KELAM')));
    expect(GameSeenStore.digest('AB'), isNot(GameSeenStore.digest('BA')));
    expect(GameSeenStore.digest(groups).length, lessThanOrEqualTo(13));
    // Sabit değer: platformlar (web dahil) ve sürümler arasında değişmemeli, yoksa eski kayıtlar tanınmaz.
    expect(GameSeenStore.digest('KALEM'), '16fopq.ckjin0');
    expect(GameSeenStore.digest('İĞNE'), '5k205.bdtgzx');
    expect(GameSeenStore.digest(''), '0.0');

    await seen.add(word, 'KALEM', wed);
    expect(store.readString(key(word)), isNot(contains('KALEM')));
    expect(store.readJson(key(word)), {
      'v': 1,
      'k': {GameSeenStore.digest('KALEM'): dayNumberOf(wed)},
    });
    expect(GameSeenStore.keyPrefix, startsWith('user.'), reason: 'çıkışta silinir');
  });

  test('önceki gün çözülen tekrar sayılır; aynı gün ve hiç çözülmeyen sayılmaz; oyunlar ayrı', () async {
    expect(seen.solvedBefore(word, 'KALEM', wed), isFalse);
    await seen.add(word, 'KALEM', wed);
    expect(seen.solvedBefore(word, 'KALEM', wed), isFalse, reason: 'aynı gün');
    expect(seen.solvedBefore(word, 'KALEM', DateTime(2026, 12, 16, 23, 59)), isFalse);
    expect(seen.solvedBefore(word, 'KALEM', DateTime(2026, 12, 17, 0, 1)), isTrue);
    expect(seen.solvedBefore(word, 'KALEM', DateTime(2026, 12, 15)), isFalse, reason: 'saat geri alınmış: geçmişte değil');
    expect(seen.solvedBefore(word, 'KELAM', DateTime(2026, 12, 17)), isFalse);
    expect(seen.solvedBefore(GameIds.wordSearch, 'KALEM', DateTime(2026, 12, 17)), isFalse, reason: 'oyun başına ayrı');
  });

  test('ilk tarih korunur; daha erken gün gelirse o yazılır', () async {
    await seen.add(word, 'KALEM', wed);
    await seen.add(word, 'KALEM', DateTime(2026, 12, 20));
    expect(seen.firstSolvedDay(word, 'KALEM'), dayNumberOf(wed));
    await seen.add(word, 'KALEM', DateTime(2026, 12, 10));
    expect(seen.firstSolvedDay(word, 'KALEM'), dayNumberOf(DateTime(2026, 12, 10)));
  });

  test('yüklemede 365 günden eskiler atılır; boş kalan kayıt silinir, değişmeyen yazılmaz', () async {
    await seen.add(word, 'ESKI', DateTime(2025, 12, 15));
    await seen.add(word, 'SINIR', DateTime(2025, 12, 16));
    await seen.add(word, 'YENI', DateTime(2026, 12, 1));
    await seen.add(GameIds.groups, 'COK ESKI', DateTime(2025, 6, 1));
    await seen.add(GameIds.wordSearch, 'DURAN', DateTime(2026, 12, 2));
    final untouched = store.readString(key(GameIds.wordSearch));

    await seen.prune([word, GameIds.groups, GameIds.wordSearch, GameIds.whereIsIt], wed);
    expect(seen.firstSolvedDay(word, 'ESKI'), isNull, reason: '366 gün önce');
    expect(seen.firstSolvedDay(word, 'SINIR'), isNotNull, reason: 'tam 365 gün önce kalır');
    expect(seen.firstSolvedDay(word, 'YENI'), isNotNull);
    expect(store.readString(key(GameIds.groups)), isNull, reason: 'boş kalan kayıt silinir');
    expect(store.readString(key(GameIds.wordSearch)), untouched);
    expect(store.readString(key(GameIds.whereIsIt)), isNull, reason: 'olmayan kayıt açılmaz');
  });

  test('oyun başına en çok 400 anahtar: aşınca en eski günler gider, yeni eklenen kalır', () async {
    final start = DateTime(2026, 1, 1);
    await store.writeJson(key(word), {
      'v': 1,
      'k': {for (var i = 0; i < GameSeenStore.maxPerGame; i++) GameSeenStore.digest('K$i'): dayNumberOf(start) + i},
    });
    await seen.add(word, 'YENI', wed);
    final k = store.readJson(key(word))!['k'] as Map;
    expect(k, hasLength(GameSeenStore.maxPerGame));
    expect(seen.firstSolvedDay(word, 'K0'), isNull, reason: 'en eski gitti');
    expect(seen.firstSolvedDay(word, 'K1'), isNotNull);
    expect(seen.firstSolvedDay(word, 'YENI'), dayNumberOf(wed));
  });

  test('bozuk kayıt hata vermez: okunabilen girdiler kalır, temizlikte yeniden yazılır', () async {
    await store.writeString(key(word), 'bozuk');
    expect(seen.solvedBefore(word, 'KALEM', wed), isFalse);
    await seen.add(word, 'KALEM', DateTime(2026, 12, 15));
    expect(seen.solvedBefore(word, 'KALEM', wed), isTrue);

    await store.writeJson(key(word), {
      'k': {GameSeenStore.digest('KALEM'): dayNumberOf(DateTime(2026, 12, 15)), 'x': 'dün', 'y': null},
    });
    expect(seen.solvedBefore(word, 'KALEM', wed), isTrue);
    await seen.prune([word], wed);
    expect(store.readJson(key(word)), {
      'v': 1,
      'k': {GameSeenStore.digest('KALEM'): dayNumberOf(DateTime(2026, 12, 15))},
    });
  });
}
