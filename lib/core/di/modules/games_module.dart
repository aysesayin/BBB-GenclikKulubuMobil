import 'package:get_it/get_it.dart';

import '../../../data/models/games/game_settings.dart';
import '../../../data/repositories/daily_tour_store.dart';
import '../../../data/repositories/games_repository.dart';
import '../../../data/services/games_service.dart';
import '../../../data/services/live/live_games_service.dart';
import '../../../features/games/data/game_records.dart';
import '../../network/api_endpoints.dart';
import '../../network/dio_client.dart';
import '../../session/session_controller.dart';
import '../../storage/cache_store.dart';
import '../locator.dart';

/// F · Oyunlar. Canlıda oyunlar cihazda oynanır, puan BU'AN Oyun görevinden gelir ([LiveGamesService]).
void registerGamesModule(GetIt sl) {
  sl
    ..registerLazySingleton<GamesService>(
      () => ApiConfig.isLive ? LiveGamesService(sl<DioClient>(instanceName: liveInstance)) : GamesService(sl()),
    )
    // Günün Turu: Oyunlar sayfası, oyun sonu "Sıradaki" düğmesi ve oyun bitişi aynı örneği kullanır.
    ..registerLazySingleton<DailyTourController>(() => DailyTourController(sl<CacheStore>()))
    // Puansız oyunların kişisel rekorları (Hızlı Parmak, Hızlı Hesap): oyun yazar, Oyunlar sayfası dinler.
    ..registerLazySingleton<GameRecords>(() => GameRecords(sl<CacheStore>()))
    // Panelden gelen oyun ayarları (aç/kapat, "doğru" eşiği): Oyunlar sayfası yazar, oyun ekranları okur.
    ..registerLazySingleton<GameSettingsController>(GameSettingsController.new)
    ..registerLazySingleton<GamesRepository>(
      () => GamesRepositoryImpl(sl(), isGuest: () => sl<SessionController>().isGuest, tour: sl<DailyTourController>()),
    );
}
