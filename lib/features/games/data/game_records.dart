import 'package:flutter/foundation.dart';

import '../../../core/storage/cache_store.dart';
import '../../../core/utils/day_key.dart' show dayKeyOf;

/// Bir oyunun cihazdaki kişisel kaydı: en iyi sonuç, oynama sayısı, son oynanan gün.
@immutable
class GameRecord {
  const GameRecord({required this.best, required this.plays, this.lastDay, this.lowerIsBetter = false});

  /// En iyi sonuç (skor ya da milisaniye; [lowerIsBetter] ise küçük olan iyi).
  final int best;

  /// Bitirilen oyun sayısı.
  final int plays;

  /// Son bitirilen gün (`yyyy-MM-dd`).
  final String? lastDay;
  final bool lowerIsBetter;

  bool playedOn(DateTime day) => lastDay == dayKeyOf(day);

  Map<String, dynamic> toJson() => {'best': best, 'plays': plays, 'lastDay': lastDay, 'lower': lowerIsBetter};

  static GameRecord? fromJson(Map<String, dynamic>? j) {
    if (j == null) return null;
    final best = j['best'];
    if (best is! int) return null;
    return GameRecord(
      best: best,
      plays: j['plays'] is int ? j['plays'] as int : 1,
      lastDay: j['lastDay'] is String ? j['lastDay'] as String : null,
      lowerIsBetter: j['lower'] == true,
    );
  }
}

/// Puansız oyunların kişisel rekorları (Hızlı Parmak, Hızlı Hesap …). Cihazda, `user.` önekli: çıkışta silinir.
/// Oyunlar sayfası dinler: rekor değişince kartta "En iyi" hemen güncellenir.
class GameRecords extends ChangeNotifier {
  GameRecords(this._store, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final CacheStore _store;
  final DateTime Function() _clock;

  static String keyOf(String gameId) => 'user.game.record.$gameId';

  GameRecord? of(String gameId) => GameRecord.fromJson(_store.readJson(keyOf(gameId)));

  /// Biten oyunun sonucunu yaz; yeni rekorsa true. İlk oyun da rekor sayılır.
  ///
  /// [finished] false → oyun sürüyor ya da daha önce sayıldı: rekor yazılır, oynama sayısı artmaz (2048: oyun birkaç
  /// oturuma yayılır, 2048'den sonra da sürer).
  Future<bool> submit(String gameId, int value, {bool lowerIsBetter = false, bool finished = true}) async {
    final old = of(gameId);
    final better = old == null || (lowerIsBetter ? value < old.best : value > old.best);
    final next = GameRecord(
      best: better ? value : old.best,
      plays: (old?.plays ?? 0) + (finished ? 1 : 0),
      lastDay: dayKeyOf(_clock()),
      lowerIsBetter: lowerIsBetter,
    );
    await _store.writeJson(keyOf(gameId), next.toJson());
    notifyListeners();
    return better;
  }
}
