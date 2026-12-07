import 'package:go_router/go_router.dart';

import '../../core/router/navigator_keys.dart';
import '../../data/models/games/game.dart';
import 'quiz/view/bursa_quiz_view.dart';
import 'view/games_view.dart';
import 'where/view/where_is_it_view.dart';
import 'word/view/daily_word_view.dart';

/// Oyun ekranlarının yolları (tam ekran, sekme çubuğu yok). Oyun kartı [Game]'i `extra` ile verir; derin bağlantıda
/// `extra` yoksa ekran ödülsüz bilgiyle açılır (puan yine BU'AN görevinden gelir).
abstract final class GameRoutes {
  static const dailyWord = '/oyun/gunun-kelimesi';
  static const whereIsIt = '/oyun/nerede-bu';
  static const quiz = '/oyun/bilgi-yarismasi';

  /// Kimliği bilinen oyunun tam ekran yolu (Hafıza Kartları alt sayfada açılır → null).
  static String? of(String gameId) => switch (gameId) {
    GameIds.dailyWord => dailyWord,
    GameIds.whereIsIt => whereIsIt,
    GameIds.quiz => quiz,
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
];
