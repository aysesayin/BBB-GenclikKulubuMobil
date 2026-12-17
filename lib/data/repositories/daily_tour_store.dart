import 'package:flutter/foundation.dart';

import '../../core/storage/cache_store.dart';
import '../../core/utils/day_key.dart' show dayKeyOf, dayNumberOf;
import '../models/games/game.dart';
import '../models/games/tour_reward.dart';

/// Günün Turu'nun bir adımı: oyun ve (bittiyse) sonucu.
@immutable
class TourStep {
  const TourStep({required this.gameId, this.finished = false, this.success = false, this.summary});

  final String gameId;

  /// Bugün bitirildi (kazanılsın kaybedilsin).
  final bool finished;
  final bool success;

  /// Oyunun özeti, ör. "Günün Kelimesi · 4/6" ([GameFinish.summary]).
  final String? summary;

  /// Özetin oyun adından sonraki kısmı ("Günün Kelimesi · 4/6" → "4/6"); ad yoksa özetin tamamı.
  String? get detail {
    final s = summary?.trim();
    if (s == null || s.isEmpty) return null;
    final i = s.indexOf(' · ');
    final rest = i < 0 ? s : s.substring(i + 3).trim();
    return rest.isEmpty ? null : rest;
  }
}

/// Günün Turu: her gün herkese aynı (en çok) 3 günlük oyun, sırayla. Biri bitince sıradaki açılır. Puan turdan gelir
/// (karar 17 Ara): üç oyun da doğru biterse günlük tur puanı, haftanın her günü hatasızsa bonus ([TourRewardKind]).
@immutable
class DailyTour {
  const DailyTour({required this.date, required this.steps});

  /// Turun günü (yerel takvim günü).
  final DateTime date;
  final List<TourStep> steps;

  /// `yyyy-MM-dd`.
  String get day => dayKeyOf(date);

  int get doneCount => steps.where((s) => s.finished).length;

  /// Doğru (kazanılmış) biten adım sayısı.
  int get correctCount => steps.where((s) => s.finished && s.success).length;

  /// Tüm adımlar bitti.
  bool get complete => steps.isNotEmpty && steps.every((s) => s.finished);

  /// Tüm adımlar doğru bitti: günün tur puanı hak edildi.
  bool get perfect => complete && steps.every((s) => s.success);

  /// Bir adım kaybedildi: tur sürse de bugünün tur puanı kaçtı.
  bool get lost => steps.any((s) => s.finished && !s.success);

  /// İlk bitmemiş adımın sırası (her zaman açıktır); tur bittiyse null.
  int? get currentIndex {
    for (var i = 0; i < steps.length; i++) {
      if (!steps[i].finished) return i;
    }
    return null;
  }

  /// Adım kilitli: bitmemiş ve bir önceki adım da bitmemiş. Derin bağlantıyla bitirilen adım kilitli sayılmaz.
  bool isLocked(int i) => i > 0 && !steps[i].finished && !steps[i - 1].finished;

  int indexOf(String gameId) => steps.indexWhere((s) => s.gameId == gameId);

  bool contains(String gameId) => indexOf(gameId) >= 0;

  TourStep? stepOf(String gameId) {
    final i = indexOf(gameId);
    return i < 0 ? null : steps[i];
  }
}

/// Günün Turu'nun cihazdaki kaydı ve durumu (tek örnek, DI'da lazy singleton).
///
/// Turun oyunları her gün yeniden seçilir ([pick]); bitirilen oyunlar güne özgü anahtarda (`user.game.tour.<gün>`)
/// tutulur. Havuzdaki her günlük oyun kaydedilir (turda olmasa da): Oyunlar sayfasındaki "Bugün oynandı" buradan gelir.
/// `user.` önekli: çıkışta ve hesap değişiminde silinir.
class DailyTourController extends ChangeNotifier {
  DailyTourController(this._store, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const keyPrefix = 'user.game.tour.';

  /// Turdaki oyun sayısı.
  static const size = 3;

  /// Turun havuzu: günlük bulmacalar, katalog sırasıyla. Hafıza Kartları, rekor oyunları (Hızlı Parmak, Hızlı Hesap)
  /// ve katalogdan kalkan Bilgi Yarışması girmez.
  static const pool = [
    GameIds.dailyWord,
    GameIds.whereIsIt,
    GameIds.puzzle,
    GameIds.groups,
    GameIds.older,
    GameIds.wordSearch,
    GameIds.target,
    GameIds.sudoku,
  ];

  /// Yüklemede bu kadar günlük eski kayıt aranıp silinir (CacheStore anahtar listelemez; arama bellekte).
  static const cleanupDays = 60;

  final CacheStore _store;
  final DateTime Function() _clock;

  List<Game>? _catalog;

  // Önbellek: aynı gün, aynı kayıt ve aynı katalogla tur yeniden kurulmaz. Kayıt dışarıdan silinirse (çıkış) yeniden kurulur.
  String? _cacheDay;
  String? _cacheRaw;
  List<Game>? _cacheCatalog;
  DailyTour? _cache;

  /// Herkese aynı gün aynı oyunlar: [available] (havuzun katalogdaki oyunları, katalog sırasıyla) döngüsünde gün sayısı
  /// d için `(d*3) % n`'den başlayan 3 ardışık oyun. 5 oyunda art arda her 5 günde her oyun 3 kez gelir. 3 ya da
  /// daha az oyun varsa tur hepsidir.
  static List<String> pick(DateTime day, List<String> available) {
    final n = available.length;
    if (n <= size) return List.unmodifiable(available);
    final start = (dayNumberOf(day) * size) % n;
    return List.unmodifiable([for (var i = 0; i < size; i++) available[(start + i) % n]]);
  }

  /// Havuzun [catalog]'daki oyunları, katalog sırasıyla. Katalog yüklenmediyse (oyun derin bağlantıyla açıldı) havuzun tamamı.
  static List<String> availableIn(List<Game>? catalog) {
    if (catalog == null) return pool;
    return <String>{
      for (final g in catalog)
        if (pool.contains(g.id)) g.id,
    }.toList();
  }

  static String keyOf(DateTime day) => '$keyPrefix${dayKeyOf(day)}';

  /// Bugünün turu (gün değiştiyse yeni günün turu). Havuzdan hiçbir oyun yoksa null.
  DailyTour? get today {
    final now = _clock();
    final day = dayKeyOf(now);
    final raw = _store.readString(keyOf(now));
    if (day != _cacheDay || raw != _cacheRaw || !identical(_catalog, _cacheCatalog)) {
      _cacheDay = day;
      _cacheRaw = raw;
      _cacheCatalog = _catalog;
      final ids = pick(now, availableIn(_catalog));
      final done = _done(_read(now));
      _cache = ids.isEmpty
          ? null
          : DailyTour(
              date: DateTime(now.year, now.month, now.day),
              steps: [
                for (final id in ids)
                  switch (done[id]) {
                    final d? => TourStep(gameId: id, finished: true, success: d.success, summary: d.summary),
                    null => TourStep(gameId: id),
                  },
              ],
            );
    }
    return _cache;
  }

  /// Bugün bitti mi (havuzdaki her günlük oyun için; turda olmasa da).
  bool playedToday(String gameId) => _done(_read(_clock())).containsKey(gameId);

  /// Tur bitti.
  bool get complete => today?.complete ?? false;

  /// Tur bitti ama kutlaması henüz gösterilmedi.
  bool get shouldCelebrate => complete && _read(_clock())?['celebrated'] != true;

  /// Katalogdaki oyun (ekrana `extra` olarak gider: ödül/hak bilgisi); katalog yüklenmediyse null.
  Game? gameOf(String gameId) {
    for (final g in _catalog ?? const <Game>[]) {
      if (g.id == gameId) return g;
    }
    return null;
  }

  /// Katalogla turu kur ve eski günlerin kayıtlarını sil.
  Future<void> load(List<Game> catalog) async {
    _catalog = List.unmodifiable(catalog);
    notifyListeners();
    await _cleanup();
  }

  /// Oyun bugün bitti (kazanıldı ya da kaybedildi). Havuz dışı oyun yok sayılır; aynı gün ikinci bitiş ilk sonucu
  /// değiştirmez (yeniden gönderim, pratik oyun).
  Future<void> markFinished(String gameId, GameFinish r) async {
    if (!pool.contains(gameId)) return;
    final now = _clock();
    final j = _read(now) ?? <String, dynamic>{};
    final done = (j['done'] is Map) ? Map<String, dynamic>.from(j['done'] as Map) : <String, dynamic>{};
    if (done.containsKey(gameId)) return;
    final summary = r.summary?.trim();
    done[gameId] = {'success': r.success, if (summary != null && summary.isNotEmpty) 'summary': summary};
    // Günün oyunları da yazılır: hafta şeridi geçmiş günü katalog değişse de aynı oyunlarla değerlendirir.
    final games = j['games'] ?? [for (final s in today?.steps ?? const <TourStep>[]) s.gameId];
    await _store.writeJson(keyOf(now), {...j, 'v': 1, 'games': games, 'done': done});
    notifyListeners();
  }

  // ── Tur puanı (karar 17 Ara) ──────────────────────────────────────────────────────────────────────────────────

  TourRewardRules _rules = TourRewardRules.none;

  /// Panelin tur puanı kuralları ([GamesViewModel] Oyunlar sayfası yüklenince verir). Yoksa [TourRewardRules.none].
  TourRewardRules get rules => _rules;

  set rules(TourRewardRules value) {
    if (value == _rules) return;
    _rules = value;
    notifyListeners();
  }

  /// Bu haftanın şeridi (pazartesi–pazar; sunucunun haftalık dönemi de pazartesi başlar). Geçmiş günler cihazdaki
  /// kayıttan: o günün turu kayıttaki oyunlar (`games`), yoksa [pick] ile yeniden kurulur.
  TourWeek get week {
    final now = _clock();
    final day = DateTime(now.year, now.month, now.day);
    final monday = DateTime(day.year, day.month, day.day - (day.weekday - DateTime.monday));
    final tour = today;
    return TourWeek(
      days: [for (var i = 0; i < 7; i++) _weekDay(DateTime(monday.year, monday.month, monday.day + i), day, tour)],
    );
  }

  TourWeekDay _weekDay(DateTime date, DateTime day, DailyTour? tour) {
    if (date.isAfter(day)) return TourWeekDay(date: date, state: TourDayState.future);
    if (date == day) {
      final state = switch (tour) {
        DailyTour(perfect: true) => TourDayState.perfect,
        DailyTour(lost: true) => TourDayState.missed,
        _ => TourDayState.open,
      };
      return TourWeekDay(date: date, state: state, isToday: true);
    }
    final j = _read(date);
    final done = _done(j);
    final ids = _gamesOf(j) ?? pick(date, availableIn(_catalog));
    // Yalnız turda olmayan günlük oyun oynandıysa tur hiç oynanmadı.
    if (!ids.any(done.containsKey)) return TourWeekDay(date: date, state: TourDayState.empty);
    final perfect = ids.every((id) => done[id]?.success ?? false);
    return TourWeekDay(date: date, state: perfect ? TourDayState.perfect : TourDayState.missed);
  }

  // Kaydedilmeyen sonuçlar (misafirde "giriş yap"): girişten sonra yeniden denensin diye yalnız bellekte, güne bağlı.
  final Map<TourRewardKind, GameScoreResult> _volatile = {};
  String? _volatileDay;

  /// Bugünün tur puanı sonuçları (henüz istenmeyen null).
  TourClaim get claim {
    final now = _clock();
    final c = _read(now)?['claim'];
    final saved = c is Map ? c : const <String, dynamic>{};
    final volatile = _volatileDay == dayKeyOf(now) ? _volatile : const <TourRewardKind, GameScoreResult>{};
    return TourClaim(
      daily: _resultOf(saved[TourRewardKind.daily.name]) ?? volatile[TourRewardKind.daily],
      weekly: _resultOf(saved[TourRewardKind.weekly.name]) ?? volatile[TourRewardKind.weekly],
    );
  }

  /// Günlük tur puanı istenmeli: bugünün turu hatasız bitti, kural var, sonuç henüz yok.
  bool get dailyClaimDue => (today?.perfect ?? false) && _rules.daily != null && claim.daily == null;

  /// Haftalık bonus istenmeli: bugün hatasız, haftanın eşiği tuttu, kural var ve bu hafta hiçbir günde bonus sonucu yok.
  bool get weeklyClaimDue {
    if (!(today?.perfect ?? false) || _rules.weekly == null || claim.weekly != null) return false;
    final w = week;
    if (!w.bonusEarned) return false;
    for (final d in w.days) {
      if (d.isToday) continue;
      if (_read(d.date)?['claim'] case {'weekly': final Object _}) return false;
    }
    return true;
  }

  /// Giriş yapıldı: bellekteki "giriş yap" sonuçları düşer, hak edilen tur puanı yeniden istenebilir
  /// ([GamesRepository.claimTourIfDue] oturum açıkken çağırır).
  void clearSignInRequired() {
    if (_volatile.isEmpty) return;
    _volatile.clear();
    notifyListeners();
  }

  /// İstenen tur puanının sonucunu bugünün kaydına yaz: bir daha istenmez. "Giriş yap" sonucu yalnız bellekte tutulur
  /// (girişten sonra yeniden denenir). Ağ hatası buraya gelmemeli: yazılmayan sonuç sonra yeniden istenir.
  Future<void> saveClaim(TourRewardKind kind, GameScoreResult result) async {
    final now = _clock();
    if (result.signInRequired) {
      final day = dayKeyOf(now);
      if (_volatileDay != day) _volatile.clear();
      _volatileDay = day;
      _volatile[kind] = result;
      notifyListeners();
      return;
    }
    final j = _read(now) ?? <String, dynamic>{};
    final c = (j['claim'] is Map) ? Map<String, dynamic>.from(j['claim'] as Map) : <String, dynamic>{};
    c[kind.name] = result.toJson();
    await _store.writeJson(keyOf(now), {...j, 'v': 1, 'claim': c});
    notifyListeners();
  }

  /// Kayıttaki sonuç; bozuksa null (hata vermez, puan yeniden istenir: dönemin anahtarı çift puan vermez).
  static GameScoreResult? _resultOf(Object? v) {
    if (v is! Map) return null;
    try {
      return GameScoreResult.fromJson(Map<String, dynamic>.from(v));
    } on Object {
      return null;
    }
  }

  static List<String>? _gamesOf(Map<String, dynamic>? j) => switch (j?['games']) {
    final List<dynamic> l when l.isNotEmpty => [for (final e in l) '$e'],
    _ => null,
  };

  /// Tamamlanan turun kutlaması gösterildi (bir kez).
  Future<void> markCelebrated() async {
    final now = _clock();
    final j = _read(now);
    if (j == null || j['celebrated'] == true) return;
    await _store.writeJson(keyOf(now), {...j, 'celebrated': true});
    notifyListeners();
  }

  /// [gameId] bittikten sonra oynanacak adım: sonraki ilk bitmemiş adım (sonda bitince baştan; derin bağlantıyla
  /// atlanan adım). [gameId] turda değilse ya da tur bittiyse null.
  String? nextAfter(String gameId) {
    final tour = today;
    if (tour == null) return null;
    final i = tour.indexOf(gameId);
    if (i < 0) return null;
    final n = tour.steps.length;
    for (var k = 1; k < n; k++) {
      final s = tour.steps[(i + k) % n];
      if (!s.finished) return s.gameId;
    }
    return null;
  }

  /// Paylaşım metni (yalnız emoji ve özet, cevap yok):
  /// ```
  /// Bursa Günün Turu · 16 Aralık
  /// 🟩 Günün Kelimesi · 4/6
  /// 🟥 Dörtlü Bul
  /// ```
  /// [title] ilk satır, [gameName] oyunun yerelleştirilmiş adı. Kaybedilen adımda özet yazılmaz; bitmemiş adım ⬜.
  String shareText({required String title, required String Function(String gameId) gameName}) {
    final b = StringBuffer('$title\n');
    for (final s in today?.steps ?? const <TourStep>[]) {
      final name = gameName(s.gameId);
      final detail = s.detail;
      if (!s.finished) {
        b.writeln('⬜ $name');
      } else if (!s.success) {
        b.writeln('🟥 $name');
      } else {
        b.writeln(detail == null ? '🟩 $name' : '🟩 $name · $detail');
      }
    }
    return b.toString();
  }

  Map<String, dynamic>? _read(DateTime day) => _store.readJson(keyOf(day));

  static Map<String, ({bool success, String? summary})> _done(Map<String, dynamic>? j) => {
    if (j?['done'] case final Map<dynamic, dynamic> m)
      for (final e in m.entries)
        if (e.key is String && pool.contains(e.key))
          e.key as String: (
            success: switch (e.value) {
              {'success': final bool s} => s,
              _ => false,
            },
            summary: switch (e.value) {
              {'summary': final String s} when s.isNotEmpty => s,
              _ => null,
            },
          ),
  };

  /// Bu haftadan (pazartesiden) önceki kayıtları [cleanupDays] gün geriye dek siler (yalnız var olanları: bellekte
  /// bakılır). Haftanın geçmiş günleri kalır: hafta şeridi ve haftalık bonus onlardan.
  Future<void> _cleanup() async {
    final now = _clock();
    final sinceMonday = now.weekday - DateTime.monday;
    final old = [
      for (var i = sinceMonday + 1; i <= cleanupDays; i++)
        if (keyOf(DateTime(now.year, now.month, now.day - i)) case final k when _store.readString(k) != null) k,
    ];
    if (old.isEmpty) return;
    await Future.wait([for (final k in old) _store.remove(k)]);
  }
}
