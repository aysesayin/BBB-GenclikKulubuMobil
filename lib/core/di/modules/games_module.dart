import 'package:get_it/get_it.dart';

import '../../../data/repositories/games_repository.dart';
import '../../../data/services/games_service.dart';
import '../../../data/services/live/live_games_service.dart';
import '../../network/api_endpoints.dart';
import '../../network/dio_client.dart';
import '../../session/session_controller.dart';
import '../locator.dart';

/// F · Oyunlar. Canlıda oyunlar cihazda oynanır, puan BU'AN beyan görevinden gelir ([LiveGamesService]).
void registerGamesModule(GetIt sl) {
  sl
    ..registerLazySingleton<GamesService>(
      () => ApiConfig.isLive ? LiveGamesService(sl<DioClient>(instanceName: liveInstance)) : GamesService(sl()),
    )
    ..registerLazySingleton<GamesRepository>(() => GamesRepositoryImpl(sl(), isGuest: () => sl<SessionController>().isGuest));
}
