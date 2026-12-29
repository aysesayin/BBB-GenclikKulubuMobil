import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../game_reward_note.dart';

/// Oyunlar sayfasındaki kategori süzgeci (Tümü = seçim yok).
enum GameCategory {
  /// Günün Kelimesi, Dörtlü Bul, Kelime Avı.
  word,

  /// Hedef Sayı, Mini Sudoku, 2048, Satranç.
  brain,

  /// Hızlı Parmak, Hızlı Hesap.
  speed,

  /// Nerede Bu?, Hangisi Daha Eski?, Bursa Yapbozu, Hafıza Kartları.
  bursa;

  /// Oyunun kategorisi; bilinmeyen tür (kategorisiz, yalnız "Tümü"nde) null.
  static GameCategory? of(GameKind kind) => switch (kind) {
    GameKind.dailyWord || GameKind.groups || GameKind.wordSearch => word,
    GameKind.target || GameKind.sudoku || GameKind.merge2048 || GameKind.chess => brain,
    GameKind.speedTap || GameKind.mathSprint => speed,
    // Bilgi Yarışması katalogdan kalktı; dönerse Bursa oyunudur.
    GameKind.whereIsIt || GameKind.older || GameKind.puzzle || GameKind.memory || GameKind.quiz => bursa,
    GameKind.other => null,
  };

  String label(AppLocalizations l) => switch (this) {
    word => l.gameHubCatWord,
    brain => l.gameHubCatBrain,
    speed => l.gameHubCatSpeed,
    bursa => l.gameHubCatBursa,
  };
}

/// Oyun türünün liste ekranındaki özellikleri: günlük bulmaca mı, sınırsız mı, yeni mi; kartın kısa tanıtım satırı.
abstract final class GameKindInfo {
  /// Her gün yeni bulmaca (herkese aynı): kartta "Günlük".
  static bool isDaily(GameKind kind) => switch (kind) {
    GameKind.dailyWord ||
    GameKind.whereIsIt ||
    GameKind.puzzle ||
    GameKind.groups ||
    GameKind.older ||
    GameKind.wordSearch ||
    GameKind.target ||
    GameKind.sudoku => true,
    _ => false,
  };

  /// İstendiği kadar oynanır (rekor oyunları, Hafıza, 2048, Satranç): kartta "Sınırsız".
  static bool isUnlimited(GameKind kind) => switch (kind) {
    GameKind.memory || GameKind.speedTap || GameKind.mathSprint || GameKind.merge2048 || GameKind.chess => true,
    _ => false,
  };

  /// Yeni eklenen oyunlar: hiç oynanmadıysa kartta "Yeni" rozeti.
  static const newKinds = {
    GameKind.wordSearch,
    GameKind.target,
    GameKind.sudoku,
    GameKind.speedTap,
    GameKind.mathSprint,
    GameKind.merge2048,
    GameKind.chess,
  };

  /// Kartın kısa tanıtımı ("5 harf, 6 tahmin"); bilinmeyen oyunda katalog açıklaması.
  static String tagline(AppLocalizations l, Game g) => switch (g.kind) {
    GameKind.dailyWord => l.gameHubTagDailyWord,
    GameKind.whereIsIt => l.gameHubTagWhereIsIt,
    GameKind.puzzle => l.gameHubTagPuzzle,
    GameKind.groups => l.gameHubTagGroups,
    GameKind.older => l.gameHubTagOlder,
    GameKind.wordSearch => l.gameHubTagWordSearch,
    GameKind.target => l.gameHubTagTarget,
    GameKind.sudoku => l.gameHubTagSudoku,
    GameKind.speedTap => l.gameHubTagSpeedTap,
    GameKind.mathSprint => l.gameHubTagMathSprint,
    GameKind.merge2048 => l.gameHubTagMerge,
    GameKind.chess => l.gameHubTagChess,
    GameKind.memory => l.gameHubTagMemory,
    GameKind.quiz || GameKind.other => g.localDescription(l),
  };
}
