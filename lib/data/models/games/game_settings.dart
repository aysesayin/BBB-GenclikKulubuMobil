import 'package:flutter/foundation.dart';

import 'game.dart';

/// Panelden yönetilen oyun ayarları (karar 17 Ara): oyun açık/kapalı ve puan için ulaşılacak hedef (eşik).
///
/// Canlıda `GET oyunlar/ayarlar` (web Oyunlar sayfası) gelir; uç yoksa, alınamazsa ya da oyun listede yoksa
/// [GameThreshold.defaults] ve "açık" geçerlidir. Puan tutarı burada değil, oyunun BU'AN
/// kuralında (`oyun-<ad>`; [GameIds.taskCodeOf]).
///
/// Yanıt sözleşmesi (web `docs/entegrasyon/mobil-oyunlar.md`):
/// ```json
/// {"oyunlar": [{"kod": "gunun-kelimesi", "aktif": true, "esik": 6}, …]}
/// ```
/// `kod` oyun kimliğinin `game-` sonrası ([GameSettings.codeOf]); `esik` null → varsayılan.
@immutable
class GameSetting {
  const GameSetting({required this.gameId, this.enabled = true, this.threshold});

  final String gameId;

  /// Kapalı oyun uygulamada görünmez; derin bağlantıyla açılınca "şu an kapalı" denir.
  final bool enabled;

  /// Puan hedefi ([GameThreshold]); null → varsayılan.
  final int? threshold;

  @override
  bool operator ==(Object other) => other is GameSetting && other.gameId == gameId && other.enabled == enabled && other.threshold == threshold;

  @override
  int get hashCode => Object.hash(gameId, enabled, threshold);
}

/// Bir oyunda puan için ulaşılacak hedefin anlamı ve sınırları. Oyunun kendisi aynı oynanır (ör. Kelime Avı 3 ipucuyla
/// biter ama puan gelmez ve sonuç ekranı nedenini söyler). Tablo web `OyunKatalogu` ile birebir aynı olmalı.
@immutable
class GameThreshold {
  const GameThreshold({required this.gameId, required this.defaultValue, required this.min, required this.max, required this.kind});

  final String gameId;
  final int defaultValue;
  final int min;
  final int max;
  final GameThresholdKind kind;

  int clamp(int? v) => (v ?? defaultValue).clamp(min, max);

  /// Oyunların hedefleri. Satrançta eşik yok: telefonu yenmek yeter.
  static const defaults = <String, GameThreshold>{
    // En çok kaç tahminde bulunmalı (Kolay Mod 8 hakla oynar; eşikten sonra bulunan kelimeye puan yok).
    GameIds.dailyWord: GameThreshold(gameId: GameIds.dailyWord, defaultValue: 6, min: 1, max: 6, kind: GameThresholdKind.maxGuesses),
    // 3 turda en çok puanın en az yüzde kaçı.
    GameIds.whereIsIt: GameThreshold(gameId: GameIds.whereIsIt, defaultValue: 40, min: 10, max: 100, kind: GameThresholdKind.minPercent),
    // En çok kaç hatayla 4 grup bulunmalı (oyun 4. hatada biter).
    GameIds.groups: GameThreshold(gameId: GameIds.groups, defaultValue: 3, min: 0, max: 3, kind: GameThresholdKind.maxMistakes),
    // En az kaç doğru seri.
    GameIds.older: GameThreshold(gameId: GameIds.older, defaultValue: 3, min: 1, max: 30, kind: GameThresholdKind.minStreak),
    // Hedefe en çok kaç uzaklık (0 = tam hedef).
    GameIds.target: GameThreshold(gameId: GameIds.target, defaultValue: 3, min: 0, max: 10, kind: GameThresholdKind.maxDistance),
    // En çok kaç ipucu.
    GameIds.wordSearch: GameThreshold(gameId: GameIds.wordSearch, defaultValue: 2, min: 0, max: 10, kind: GameThresholdKind.maxHints),
    // En çok kaç hatalı giriş.
    GameIds.sudoku: GameThreshold(gameId: GameIds.sudoku, defaultValue: 3, min: 0, max: 20, kind: GameThresholdKind.maxMistakes),
    // En çok kaç saniyede (0 = süre şartı yok).
    GameIds.puzzle: GameThreshold(gameId: GameIds.puzzle, defaultValue: 300, min: 0, max: 1800, kind: GameThresholdKind.maxSeconds),
    // 1–25 en çok kaç saniyede (cezalar dahil).
    GameIds.speedTap: GameThreshold(gameId: GameIds.speedTap, defaultValue: 45, min: 10, max: 300, kind: GameThresholdKind.maxSeconds),
    // 60 saniyede en az kaç doğru.
    GameIds.mathSprint: GameThreshold(gameId: GameIds.mathSprint, defaultValue: 12, min: 1, max: 60, kind: GameThresholdKind.minCorrect),
    // En çok kaç hamlede (6 çift).
    GameIds.memory: GameThreshold(gameId: GameIds.memory, defaultValue: 12, min: 6, max: 60, kind: GameThresholdKind.maxMoves),
    // En az hangi karo.
    GameIds.merge2048: GameThreshold(gameId: GameIds.merge2048, defaultValue: 256, min: 32, max: 2048, kind: GameThresholdKind.minTile),
  };
}

/// Eşiğin birimi (panel etiketi ve sonuç ekranı metni buna göre).
enum GameThresholdKind { maxGuesses, minPercent, maxMistakes, minStreak, maxDistance, maxHints, maxSeconds, minCorrect, maxMoves, minTile }

/// Tüm oyunların ayarları.
@immutable
class GameSettings {
  const GameSettings([this._byId = const {}]);

  /// Hiç ayar gelmedi: her oyun açık, eşikler varsayılan.
  static const none = GameSettings();

  final Map<String, GameSetting> _byId;

  /// `game-gunun-kelimesi` → `gunun-kelimesi` (web `kod`).
  static String codeOf(String gameId) => gameId.startsWith('game-') ? gameId.substring(5) : gameId;

  /// `gunun-kelimesi` → `game-gunun-kelimesi`.
  static String gameIdOf(String code) => code.startsWith('game-') ? code : 'game-$code';

  factory GameSettings.of(Iterable<GameSetting> items) => GameSettings({for (final s in items) s.gameId: s});

  /// Oyun açık (listede yoksa açık).
  bool enabledOf(String gameId) => _byId[gameId]?.enabled ?? true;

  /// Oyunun geçerli puan hedefi (sınırlara kırpılmış); eşiksiz oyunda null.
  int? thresholdOf(String gameId) => GameThreshold.defaults[gameId]?.clamp(_byId[gameId]?.threshold);

  Iterable<GameSetting> get items => _byId.values;

  @override
  bool operator ==(Object other) => other is GameSettings && mapEquals(other._byId, _byId);

  @override
  int get hashCode => Object.hashAllUnordered(_byId.values);
}

/// Uygulamanın geçerli oyun ayarları (DI'da tek örnek). Oyunlar sayfası yüklenince [GamesViewModel] günceller;
/// oyun ekranları eşiği buradan okur (kayıtlı değilse — testlerde — varsayılan).
class GameSettingsController extends ChangeNotifier {
  GameSettings _settings = GameSettings.none;

  GameSettings get settings => _settings;

  set settings(GameSettings value) {
    if (value == _settings) return;
    _settings = value;
    notifyListeners();
  }

  bool enabledOf(String gameId) => _settings.enabledOf(gameId);

  int? thresholdOf(String gameId) => _settings.thresholdOf(gameId);
}
