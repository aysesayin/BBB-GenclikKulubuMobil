import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/locator.dart';
import '../../core/router/navigator_keys.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/games/game.dart';
import '../../data/models/games/game_settings.dart';
import '../../l10n/l10n.dart';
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
import 'widgets/game_reward_note.dart';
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

/// Oyun ekranları: kök gezginde tam ekran. Panelden kapatılan oyun ekran yerine "şu an kapalı" der ([GameClosedGate]).
final List<RouteBase> gamesRootRoutes = [
  _game(GameRoutes.dailyWord, GameIds.dailyWord, (g) => DailyWordView(game: g)),
  _game(GameRoutes.whereIsIt, GameIds.whereIsIt, (g) => WhereIsItView(game: g)),
  _game(GameRoutes.quiz, GameIds.quiz, (g) => BursaQuizView(game: g)),
  _game(GameRoutes.puzzle, GameIds.puzzle, (g) => PuzzleView(game: g)),
  _game(GameRoutes.groups, GameIds.groups, (g) => GroupsView(game: g)),
  _game(GameRoutes.older, GameIds.older, (g) => OlderView(game: g)),
  _game(GameRoutes.memory, GameIds.memory, (g) => MemoryGameView(game: g)),
  _game(GameRoutes.wordSearch, GameIds.wordSearch, (g) => WordSearchView(game: g)),
  _game(GameRoutes.target, GameIds.target, (g) => TargetView(game: g)),
  _game(GameRoutes.sudoku, GameIds.sudoku, (g) => SudokuView(game: g)),
  _game(GameRoutes.speedTap, GameIds.speedTap, (g) => SpeedTapView(game: g)),
  _game(GameRoutes.mathSprint, GameIds.mathSprint, (g) => MathSprintView(game: g)),
];

GoRoute _game(String path, String gameId, Widget Function(Game? game) screen) => GoRoute(
  path: path,
  parentNavigatorKey: rootNavigatorKey,
  builder: (_, s) => GameClosedGate(gameId: gameId, child: screen(s.extra is Game ? s.extra! as Game : null)),
);

/// Panelden kapatılan oyun (karar 17 Ara): derin bağlantı, bildirim, BU'AN görevi ya da turnuva açarsa oyun yerine
/// "şu an kapalı" ekranı, Oyunlar'a dönüş düğmesiyle. Ayar [GameSettingsController]'dan (Oyunlar sayfası doldurur);
/// bilinmiyorsa (sayfa hiç açılmadı, DI'sız test) oyun açık sayılır. Karar ekran açılınca bir kez verilir: oyun sürerken
/// ayar tazelenirse oyun kesilmez.
class GameClosedGate extends StatefulWidget {
  const GameClosedGate({super.key, required this.gameId, required this.child, this.settings});

  final String gameId;
  final Widget child;

  /// Verilmezse DI'daki controller (kayıtlı değilse açık).
  final GameSettingsController? settings;

  @override
  State<GameClosedGate> createState() => _GameClosedGateState();
}

class _GameClosedGateState extends State<GameClosedGate> {
  late final bool _open = _settings?.enabledOf(widget.gameId) ?? true;

  GameSettingsController? get _settings =>
      widget.settings ?? (sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>() : null);

  @override
  Widget build(BuildContext context) {
    if (_open) return widget.child;
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: Game(id: widget.gameId, title: '').localTitle(l), titleSize: 24),
          Expanded(
            child: EmptyState(
              title: l.gameSettingsClosedTitle,
              message: l.gameSettingsClosedBody,
              ctaLabel: l.gameSettingsBackToGames,
              onCta: () => context.go(Routes.games),
            ),
          ),
        ],
      ),
    );
  }
}
