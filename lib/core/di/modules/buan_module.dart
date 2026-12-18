import 'package:get_it/get_it.dart';

import '../../../data/repositories/buan_repository.dart';
import '../../../data/services/buan_service.dart';
import '../../../data/services/live/live_buan_service.dart';
import '../../../features/buan/points/buan_points_store.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/session_controller.dart';
import '../locator.dart';

/// buan özelliğinin service + repository kayıtları. Canlıda görevler ve geçmiş `buan/*` uçlarından gelir.
void registerBuanModule(GetIt sl) {
  sl
    ..registerLazySingleton<BuanService>(
      () => LiveFeatures.on(LiveDomain.buan) ? LiveBuanService(sl<DioClient>(instanceName: liveInstance)) : BuanService(sl()),
    )
    ..registerLazySingleton<BuanRepository>(
      () => BuanRepositoryImpl(sl(), session: sl<SessionController>(), userId: () => sl<SessionController>().user?.id),
    )
    // Her sayfanın gösterdiği BU'AN puanı ve yolda puan tek yerde (ana sayfa, BU'AN, Kartım, pazar, Puanlarım).
    ..registerLazySingleton<BuanPointsStore>(
      () => BuanPointsStore(sl(), session: sl<SessionController>(), userId: () => sl<SessionController>().user?.id),
    );
}
