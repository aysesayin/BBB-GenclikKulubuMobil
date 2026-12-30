import 'package:flutter/foundation.dart';

import '../../core/storage/cache_store.dart';
import '../../core/utils/day_key.dart' show dayKeyOf;
import '../models/games/game.dart';
import 'game_seen_store.dart';

/// Bugünkü oyun puanlarının özeti: kaç oyundan puan alındı, toplam kaç oyun puan veriyor, kaç BU'AN eder.
typedef GameDayTotals = ({int earned, int total, int points, int maxPoints});

/// Oyunların cihazdaki günlük kaydı (tek örnek, DI'da lazy singleton). Puan her oyundan ayrı gelir (karar 30 Ara): oyunun
/// hedefine ulaşan kişi günde bir kez, panelde `oyun-<ad>` kodlu görevin tutarını alır.
///
/// Güne özgü anahtarda (`user.game.day.<gün>`) iki şey durur: bugün biten günlük bulmacalar (kartta "Bugün oynandı") ve
/// bugün puanı alınan oyunlar ("Bugün alındı"; sunucu listesi tazelenmeden de doğru görünsün). Tekrar koruması (karar
/// 17 Ara): doğru çözülen içerikler ([GameFinish.contentKey]) [GameSeenStore]'da; daha önceki bir günde çözülen bulmaca
/// yeniden gelirse puan istenmez. `user.` önekli: çıkışta ve hesap değişiminde silinir.
class GameDayController extends ChangeNotifier {
  GameDayController(this._store, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now, _seen = GameSeenStore(_store);

  static const keyPrefix = 'user.game.day.';

  /// Kaldırılan Günün Turu'nun kayıtları: temizlikte silinir.
  static const oldTourPrefix = 'user.game.tour.';

  /// Günde bir oynanan bulmacalar (her gün yenisi gelir, biten gün yeniden oynanmaz).
  static const dailyGames = {
    GameIds.dailyWord,
    GameIds.whereIsIt,
    GameIds.puzzle,
    GameIds.groups,
    GameIds.older,
    GameIds.wordSearch,
    GameIds.target,
    GameIds.sudoku,
  };

  /// Yüklemede bu kadar günlük eski kayıt aranıp silinir (CacheStore anahtar listelemez; arama bellekte).
  static const cleanupDays = 60;

  final CacheStore _store;
  final DateTime Function() _clock;
  final GameSeenStore _seen;

  List<Game> _catalog = const [];

  static String keyOf(DateTime day) => '$keyPrefix${dayKeyOf(day)}';

  /// Oyunlar sayfasının katalogu (açık oyunlar, tutar ve haklarıyla): "Sıradaki oyun" bundan seçilir. Eski günlerin
  /// kayıtları ve bir yıldan eski çözülen içerikler de burada silinir.
  Future<void> load(List<Game> catalog) async {
    _catalog = List.unmodifiable(catalog);
    notifyListeners();
    await Future.wait([_cleanup(), _seen.prune(dailyGames, _clock())]);
  }

  /// Katalogdaki oyun; Oyunlar sayfası daha açılmadıysa null.
  Game? gameOf(String gameId) => _catalog.where((g) => g.id == gameId).firstOrNull;

  /// Katalogda puan veren oyun var.
  bool get hasRewards => _catalog.any((g) => g.reward > 0);

  /// Günlük bulmaca bugün bitirildi (kazanılsın kaybedilsin).
  bool playedToday(String gameId) => _done().containsKey(gameId);

  /// Bugünün puanı bu cihazda alındı (ya da sunucu "zaten alındı" dedi).
  bool claimedToday(String gameId) => _claimed().contains(gameId);

  /// Bu oyundan şu an puan kazanılabilir: oyun puanlı, hakkı duruyor, bugünkü bulmaca kaybedilmedi ya da tekrar değil.
  bool canEarn(Game g) {
    if (g.reward <= 0) return false;
    if (_done()[g.id] case final d? when !d.success || d.repeat) return false;
    final quota = g.playsPerDay;
    if (quota == null) return true;
    return g.playsLeft > 0 && !(quota <= 1 && claimedToday(g.id));
  }

  /// Bugünün puanı alındı: bu cihazda ya da (günlük hak bittiyse) başka cihazda.
  bool earnedToday(Game g) =>
      g.reward > 0 && (claimedToday(g.id) || (g.period == GamePeriod.day && g.playsPerDay != null && g.playsLeft <= 0));

  /// Bugünün özeti. Hakkı başka gün biten oyun (ör. haftada bir) sayılmaz; kaybedilen günlük bulmaca toplamda kalır.
  GameDayTotals totalsOf(Iterable<Game> games) {
    var earned = 0, total = 0, points = 0, maxPoints = 0;
    for (final g in games) {
      if (g.reward <= 0) continue;
      final got = earnedToday(g);
      if (!got && g.playsPerDay != null && g.playsLeft <= 0) continue;
      total++;
      maxPoints += g.reward;
      if (!got) continue;
      earned++;
      points += g.reward;
    }
    return (earned: earned, total: total, points: points, maxPoints: maxPoints);
  }

  /// [gameId]'den sonra puan kazanılabilecek ilk oyun (katalog sırasıyla, sonda bitince baştan); kalmadıysa null.
  Game? nextEarnable(String gameId) {
    final n = _catalog.length;
    final at = _catalog.indexWhere((g) => g.id == gameId);
    for (var k = 1; k <= n; k++) {
      final g = _catalog[(at + k) % n];
      if (g.id != gameId && canEarn(g)) return g;
    }
    return null;
  }

  /// Oyun bitti. Günlük bulmacada bugünün kaydına yazılır; aynı gün ikinci bitiş (yeniden gönderim, pratik) ilkini
  /// değiştirmez. Dönen değer: çözülen içerik tekrar mı (daha önceki bir günde de doğru çözülmüştü → puan istenmez).
  Future<bool> markFinished(String gameId, GameFinish r) async {
    if (!dailyGames.contains(gameId)) return false;
    final now = _clock();
    final key = switch (r.contentKey?.trim()) {
      final k? when r.success && k.isNotEmpty => k,
      _ => null,
    };
    final before = _done()[gameId];
    if (before != null) {
      if (key != null) await _seen.add(gameId, key, now);
      return before.repeat;
    }
    final repeat = key != null && _seen.solvedBefore(gameId, key, now);
    final j = _read();
    await _store.writeJson(keyOf(now), {
      ...j,
      'v': 1,
      'done': {
        if (j['done'] case final Map<dynamic, dynamic> m) ...m.cast<String, dynamic>(),
        gameId: {'success': r.success, if (repeat) 'repeat': true},
      },
    });
    if (key != null) await _seen.add(gameId, key, now);
    notifyListeners();
    return repeat;
  }

  /// Bugünün puanı alındı.
  Future<void> markClaimed(String gameId) async {
    final claimed = _claimed();
    if (claimed.contains(gameId)) return;
    await _store.writeJson(keyOf(_clock()), {
      ..._read(),
      'v': 1,
      'claimed': [...claimed, gameId],
    });
    notifyListeners();
  }

  Map<String, dynamic> _read() => _store.readJson(keyOf(_clock())) ?? const {};

  /// Bugün biten günlük bulmacalar; bozuk girdi atlanır.
  Map<String, ({bool success, bool repeat})> _done() => {
    if (_read()['done'] case final Map<dynamic, dynamic> m)
      for (final e in m.entries)
        if (e.key is String && dailyGames.contains(e.key))
          e.key as String: (
            success: switch (e.value) {
              {'success': true} => true,
              _ => false,
            },
            repeat: switch (e.value) {
              {'repeat': true} => true,
              _ => false,
            },
          ),
  };

  List<String> _claimed() => [
    if (_read()['claimed'] case final List<dynamic> l)
      for (final id in l)
        if (id is String) id,
  ];

  /// Bugünden önceki günlük kayıtları ve kaldırılan turun kayıtlarını siler (yalnız var olanları: bellekte bakılır).
  Future<void> _cleanup() async {
    final now = _clock();
    final old = [
      for (var i = 0; i <= cleanupDays; i++)
        if (DateTime(now.year, now.month, now.day - i) case final day)
          for (final k in [if (i > 0) keyOf(day), '$oldTourPrefix${dayKeyOf(day)}'])
            if (_store.readString(k) != null) k,
    ];
    await Future.wait([for (final k in old) _store.remove(k)]);
  }
}
