import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

import '../../../data/repositories/buan_tasks_repository.dart';
import '../../../data/repositories/games_repository.dart';
import '../../../data/services/buan_tasks_service.dart';
import '../../../data/services/games_service.dart';
import '../../../data/services/live/live_buan_tasks_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../storage/cache_store.dart';
import '../../utils/install_id.dart';
import '../locator.dart';

/// buan_tasks (E7–E12) + games (F) özelliklerinin service + repository kayıtları.
// TODO(varsayım): Oyunlar için ayrı modül dosyası yok (locator çekirdekte); entegratör isterse games_module.dart'a ayırabilir.
void registerBuanTasksModule(GetIt sl) {
  sl
    // Canlıda yalnız Günlük Şans (`buan/gorevler` içindeki SANS görevi); diğer akışların ucu yok.
    ..registerLazySingleton<BuanTasksService>(
      () => LiveFeatures.on(LiveDomain.buan) ? LiveBuanTasksService(
              sl<DioClient>(instanceName: liveInstance),
              deviceId: () => installId(sl<CacheStore>()),
              stepSource: () => defaultTargetPlatform == TargetPlatform.iOS ? 'HEALTHKIT' : 'GOOGLE_FIT',
            ) : BuanTasksService(sl()),
    )
    ..registerLazySingleton<DailySpinRepository>(() => DailySpinRepositoryImpl(sl()))
    ..registerLazySingleton<WatchEarnRepository>(() => WatchEarnRepositoryImpl(sl()))
    ..registerLazySingleton<StepsRepository>(() => StepsRepositoryImpl(sl()))
    ..registerLazySingleton<QuizRepository>(() => QuizRepositoryImpl(sl()))
    ..registerLazySingleton<ReferralRepository>(() => ReferralRepositoryImpl(sl()))
    ..registerLazySingleton<PhotoReportRepository>(() => PhotoReportRepositoryImpl(sl()))
    ..registerLazySingleton<GamesService>(() => GamesService(sl()))
    ..registerLazySingleton<GamesRepository>(() => GamesRepositoryImpl(sl()));
}
