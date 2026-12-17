import '../../core/storage/cache_store.dart';
import '../../core/utils/day_key.dart' show dayNumberOf;

/// Doğru çözülen içeriklerin cihazdaki kaydı (tekrar koruması, karar 17 Ara): oyun başına içerik anahtarı
/// ([GameFinish.contentKey]) → ilk doğru çözüldüğü gün. Kişi bir içeriği daha önceki bir günde doğru çözdüyse ve içerik
/// yeniden gelirse Günün Turu o adımı "tekrar" sayar ([DailyTourController.markFinished]).
///
/// Oyun başına tek kayıt (`user.game.seen.<oyun>`): `{"v": 1, "k": {"<özet>": <gün sayısı>}}`. Anahtarın kendisi değil
/// kısa özeti ([digest]) saklanır: Dörtlü Bul'un 16 kelimesi gibi uzun anahtarlar yer kaplamaz, cevaplar düz yazı durmaz.
/// Gün, [dayNumberOf] sayısı. `user.` önekli: çıkışta ve hesap değişiminde silinir (bu kabul).
///
/// Büyüme sınırlı: [keepDays] günden eski kayıtlar yüklemede atılır ([prune]), oyun başına en çok [maxPerGame] anahtar
/// tutulur (aşınca en eskiler gider). Günlük oyunda bu bir yılı aşar.
class GameSeenStore {
  GameSeenStore(this._store);

  static const keyPrefix = 'user.game.seen.';

  /// Bu kadar günden eski kayıt atılır.
  static const keepDays = 365;

  /// Oyun başına en çok anahtar.
  static const maxPerGame = 400;

  final CacheStore _store;

  static String keyOf(String gameId) => '$keyPrefix$gameId';

  /// İçerik anahtarının kısa, platformdan bağımsız özeti (iki ayrı modlu polinom karması, 36 tabanında; ara değerler
  /// 2^53'ün altında kalır, web'de de aynı sonuç). 400 anahtarda çakışma olasılığı yok sayılacak kadar küçük.
  static String digest(String contentKey) {
    var a = 0;
    var b = 0;
    for (final c in contentKey.codeUnits) {
      a = (a * 31 + c) % 2147483647;
      b = (b * 131 + c) % 2147483629;
    }
    return '${a.toRadixString(36)}.${b.toRadixString(36)}';
  }

  /// [contentKey]'in ilk doğru çözüldüğü gün ([dayNumberOf]); hiç çözülmediyse null.
  int? firstSolvedDay(String gameId, String contentKey) => _read(gameId)[digest(contentKey)];

  /// [contentKey] [day]'den önceki bir günde doğru çözüldü (aynı gün sayılmaz).
  bool solvedBefore(String gameId, String contentKey, DateTime day) {
    final first = firstSolvedDay(gameId, contentKey);
    return first != null && first < dayNumberOf(day);
  }

  /// [contentKey] [day]'de doğru çözüldü. İlk tarih korunur (daha erken bir gün varsa değişmez); sınır aşılırsa en eski
  /// anahtarlar atılır.
  Future<void> add(String gameId, String contentKey, DateTime day) async {
    final m = _read(gameId);
    final d = digest(contentKey);
    final today = dayNumberOf(day);
    final prev = m[d];
    if (prev != null && prev <= today) return;
    m[d] = today;
    _trim(m);
    await _write(gameId, m);
  }

  /// [gameIds]'in kayıtlarında [keepDays] günden eskileri atar (yalnız değişen kayıt yazılır; boş kalan silinir).
  Future<void> prune(Iterable<String> gameIds, DateTime now) async {
    final oldest = dayNumberOf(now) - keepDays;
    await Future.wait([
      for (final id in gameIds)
        if (_store.readString(keyOf(id)) != null) _prune(id, oldest),
    ]);
  }

  Future<void> _prune(String gameId, int oldest) async {
    final m = _read(gameId);
    final before = m.length;
    m.removeWhere((_, day) => day < oldest);
    _trim(m);
    if (m.isEmpty) return _store.remove(keyOf(gameId));
    // Bozuk kayıt da yeniden yazılır (okunabilen kısmıyla).
    if (m.length != before || _store.readJson(keyOf(gameId))?['v'] != 1) await _write(gameId, m);
  }

  /// Sınırı aşan en eski anahtarları atar.
  static void _trim(Map<String, int> m) {
    if (m.length <= maxPerGame) return;
    final byDay = m.entries.toList()..sort((x, y) => x.value.compareTo(y.value));
    for (final e in byDay.take(m.length - maxPerGame)) {
      m.remove(e.key);
    }
  }

  /// Kayıt; yoksa ya da bozuksa boş (hata vermez). Bozuk girdiler atlanır.
  Map<String, int> _read(String gameId) => {
    if (_store.readJson(keyOf(gameId))?['k'] case final Map<dynamic, dynamic> k)
      for (final e in k.entries)
        if (e case MapEntry(key: final String key, value: final int day)) key: day,
  };

  Future<void> _write(String gameId, Map<String, int> m) => _store.writeJson(keyOf(gameId), {'v': 1, 'k': m});
}
