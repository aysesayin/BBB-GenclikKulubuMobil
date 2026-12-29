import 'package:flutter/widgets.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../data/models/games/game.dart';
import '../game_icons.dart';

/// Oyunun çerçevedeki kimliği: ikonu ve karo rengi (Oyunlar listesindeki kartla aynı). "Nasıl oynanır?" başlığı ve
/// "Sıradaki" düğmesi bunu kullanır; oyun kendi ekranında da kullanabilir (`GameLook.tileOf(p, GameIds.groups)`).
///
/// Karo rengi pastel bir dolgudur; üstündeki ikon / yazı [onTileOf] ile çizilir (açık ve koyu temada aynı).
abstract final class GameLook {
  /// Oyunun çizgi ikonu (`GameIcons` / `AppIcons` yolu); bilinmeyen oyunda genel oyun ikonu.
  static String iconOf(String? gameId) => switch (gameId) {
    GameIds.dailyWord => GameIcons.word,
    GameIds.whereIsIt => AppIcons.pin,
    GameIds.quiz => AppIcons.question,
    GameIds.memory => GameIcons.memory,
    GameIds.puzzle => GameIcons.puzzle,
    GameIds.groups => GameIcons.groups,
    GameIds.older => GameIcons.older,
    GameIds.wordSearch => GameIcons.wordSearch,
    GameIds.target => GameIcons.target,
    GameIds.sudoku => GameIcons.sudoku,
    GameIds.speedTap => GameIcons.speedTap,
    GameIds.mathSprint => GameIcons.mathSprint,
    GameIds.merge2048 => GameIcons.merge2048,
    GameIds.chess => GameIcons.chess,
    _ => AppIcons.game,
  };

  /// Oyunun pastel karo rengi; bilinmeyen oyunda turkuazın yumuşak tonu.
  static Color tileOf(AppPalette p, String? gameId) => _tile(p, gameId) ?? p.tealS;

  /// [tileOf] üstündeki ikon / yazı rengi (≥ 4.5:1): pastel karoda `onTile`, bilinmeyen oyunda `teal`.
  static Color onTileOf(AppPalette p, String? gameId) => _tile(p, gameId) == null ? p.teal : p.onTile;

  static Color? _tile(AppPalette p, String? gameId) => switch (gameId) {
    GameIds.dailyWord || GameIds.target || GameIds.merge2048 => p.tile6,
    GameIds.whereIsIt || GameIds.mathSprint => p.tile2,
    GameIds.puzzle || GameIds.sudoku => p.tile4,
    GameIds.groups || GameIds.wordSearch => p.tile5,
    GameIds.older || GameIds.chess => p.tile3,
    GameIds.memory || GameIds.speedTap => p.tile1,
    _ => null,
  };
}
