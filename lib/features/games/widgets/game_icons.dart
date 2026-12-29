import '../../../core/widgets/app_icons.dart';
import '../../../data/models/games/game.dart';

/// Oyunlara özgü ikon yolları (24×24).
abstract final class GameIcons {
  static const memory = 'M3 4h8v10H3zM13 10h8v10h-8zM7 9h.01M17 15h.01';

  /// Harf karoları (Günün Kelimesi).
  static const word = 'M3 7h5v5H3zM9.5 7h5v5h-5zM16 7h5v5h-5zM3 14h5v5H3zM5.5 9.5h.01M12 9.5h.01';

  /// Yapboz parçası (Bursa Yapbozu).
  static const puzzle = 'M5 8h3.5a2 2 0 1 1 4 0H16v3.5a2 2 0 1 1 0 4V19h-3.5a2 2 0 1 0-4 0H5v-3.5a2 2 0 1 0 0-4z';

  /// Dört kare, biri işaretli (Dörtlü Bul).
  static const groups = 'M3 3h8v8H3zM13 3h8v8h-8zM3 13h8v8H3zM13 13h8v8h-8zM15.5 17l1.5 1.5 3-3';

  /// Kum saati (Hangisi Daha Eski?).
  static const older = 'M6 3h12M6 21h12M7 3v2a5 5 0 0 0 10 0V3M7 21v-2a5 5 0 0 1 10 0v2M12 10v4';

  /// Büyüteç ve harf karoları (Kelime Avı).
  static const wordSearch = 'M3 3h6v6H3zM3 13h6v6H3zM13 3h6v6h-6zM12 16.5a4 4 0 1 0 8 0a4 4 0 1 0-8 0M19 19.5l2.5 2.5';

  /// Hedef tahtası (Hedef Sayı).
  static const target = 'M3 12a9 9 0 1 0 18 0a9 9 0 1 0-18 0M7 12a5 5 0 1 0 10 0a5 5 0 1 0-10 0M11 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0';

  /// 3×3 ızgara (Mini Sudoku).
  static const sudoku = 'M3 3h18v18H3zM9 3v18M15 3v18M3 9h18M3 15h18';

  /// Şimşek (Hızlı Parmak).
  static const speedTap = 'M13 2L4 14h7l-1 8 9-12h-7z';

  /// Artı, eksi, çarpı, bölü (Hızlı Hesap).
  static const mathSprint = 'M4 7h6M7 4v6M14 7h6M5 15l4 4M9 15l-4 4M14 17h6M17 14h.01M17 20h.01';

  /// Dört karo, biri dolu, artı işaretli (2048).
  static const merge2048 = 'M3 3h8v8H3zM13 3h8v8h-8zM3 13h8v8H3zM17 14v6M14 17h6';

  /// Satranç kalesi (Satranç).
  static const chess = 'M6 3v5l2.5 2.5L7.5 18h9l-1-7.5L18 8V3h-3v2.5h-1.5V3h-3v2.5H9V3zM5 21h14M7.5 18L6 21M16.5 18l1.5 3';

  static const trophyArt = 'M90 60h60v30a30 30 0 0 1-60 0zM120 120v26M100 150h40';

  /// Hafıza kartı sembolleri: koza, kılıç-kalkan, Karagöz, kubbe, teleferik, kestane.
  // TODO(varsayım): Sembol çizimleri yer tutucu; illüstratör setiyle değişecek.
  static const symbols = [
    'M12 3c4 0 6 4 6 9s-2 9-6 9-6-4-6-9 2-9 6-9zM7 9h10M6.5 13h11M7 17h10',
    'M12 3l7 3v6c0 4.5-3 7.5-7 9-4-1.5-7-4.5-7-9V6zM12 7v10M9 10h6',
    'M4 5c5-2 11-2 16 0v6a8 8 0 0 1-16 0zM9 10h.01M15 10h.01M9 15c2 1.5 4 1.5 6 0',
    'M3 21h18M5 21v-6a7 7 0 0 1 14 0v6M12 8V4M10 5h4',
    'M2 4l20 4M12 6v4M6 10h12l-1 9H7zM9 13h6',
    'M12 5c4.5 0 8 3 8 7.5S16.5 20 12 20s-8-3-8-7.5S7.5 5 12 5zM12 5c1-1.5 2.5-2 4-2M9 16h6',
  ];

  static String of(GameKind kind) => switch (kind) {
    GameKind.quiz => AppIcons.question,
    GameKind.whereIsIt => AppIcons.pin,
    GameKind.memory => memory,
    GameKind.dailyWord => word,
    GameKind.puzzle => puzzle,
    GameKind.groups => groups,
    GameKind.older => older,
    GameKind.wordSearch => wordSearch,
    GameKind.target => target,
    GameKind.sudoku => sudoku,
    GameKind.speedTap => speedTap,
    GameKind.mathSprint => mathSprint,
    GameKind.merge2048 => merge2048,
    GameKind.chess => chess,
    GameKind.other => AppIcons.game,
  };
}
