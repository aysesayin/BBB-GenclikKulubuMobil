import 'package:go_router/go_router.dart';

import '../../core/router/navigator_keys.dart';
import '../../data/models/games/game.dart';
import 'groups/view/groups_view.dart';
import 'math_sprint/view/math_sprint_view.dart';
import 'older/view/older_view.dart';
import 'puzzle/view/puzzle_view.dart';
import 'quiz/view/bursa_quiz_view.dart';
import 'speed_tap/view/speed_tap_view.dart';
import 'sudoku/view/sudoku_view.dart';
import 'target/view/target_view.dart';
import 'view/games_view.dart';
import 'where/view/where_is_it_view.dart';
import 'widgets/memory_game_view.dart';
import 'word/view/daily_word_view.dart';
import 'word_search/view/word_search_view.dart';

/// Oyun ekranlarının yolları (tam ekran, sekme çubuğu yok). Oyun kartı [Game]'i `extra` ile verir; derin bağlantıda
/// `extra` yoksa ekran ödülsüz bilgiyle açılır (puan yine BU'AN görevinden gelir).
abstract final class GameRoutes {
  static const dailyWord = '/oyun/gunun-kelimesi';
  static const whereIsIt = '/oyun/nerede-bu';
  static const quiz = '/oyun/bilgi-yarismasi';
  static const puzzle = '/oyun/yapboz';
  static const groups = '/oyun/dortlu-bul';
  static const older = '/oyun/hangisi-daha-eski';
  static const memory = '/oyun/hafiza-kartlari';
  static const wordSearch = '/oyun/kelime-avi';
  static const target = '/oyun/hedef-sayi';
  static const sudoku = '/oyun/mini-sudoku';
  static const speedTap = '/oyun/hizli-parmak';
  static const mathSprint = '/oyun/hizli-hesap';

  /// Kimliği bilinen oyunun tam ekran yolu; bilinmiyorsa null.
  static String? of(String gameId) => switch (gameId) {
    GameIds.dailyWord => dailyWord,
    GameIds.whereIsIt => whereIsIt,
    GameIds.quiz => quiz,
    GameIds.puzzle => puzzle,
    GameIds.groups => groups,
    GameIds.older => older,
    GameIds.memory => memory,
    GameIds.wordSearch => wordSearch,
    GameIds.target => target,
    GameIds.sudoku => sudoku,
    GameIds.speedTap => speedTap,
    GameIds.mathSprint => mathSprint,
    _ => null,
  };
}

/// F · Oyunlar — Keşfet sekmesinin alt rotası (`/kesfet/oyunlar`, sekme çubuğu görünür).
final List<RouteBase> gamesKesfetRoutes = [GoRoute(path: 'oyunlar', builder: (_, _) => const GamesView())];

/// Oyun ekranları: kök gezginde tam ekran.
final List<RouteBase> gamesRootRoutes = [
  GoRoute(
    path: GameRoutes.dailyWord,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => DailyWordView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.whereIsIt,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => WhereIsItView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.quiz,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => BursaQuizView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.puzzle,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => PuzzleView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.groups,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => GroupsView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.older,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => OlderView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.memory,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => MemoryGameView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.wordSearch,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => WordSearchView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.target,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => TargetView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.sudoku,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => SudokuView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.speedTap,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => SpeedTapView(game: s.extra is Game ? s.extra! as Game : null),
  ),
  GoRoute(
    path: GameRoutes.mathSprint,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => MathSprintView(game: s.extra is Game ? s.extra! as Game : null),
  ),
];
