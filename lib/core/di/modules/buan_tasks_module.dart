import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

import '../../../data/repositories/buan_tasks_repository.dart';
import '../../../data/services/buan_tasks_service.dart';
import '../../../data/services/live/live_buan_tasks_service.dart';
import '../../../data/services/live/live_document_uploader.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/session_controller.dart';
import '../../storage/cache_store.dart';
import '../../utils/install_id.dart';
import '../locator.dart';

/// buan_tasks (E7–E12) özelliğinin service + repository kayıtları. Oyunlar (F): `games_module.dart`.
void registerBuanTasksModule(GetIt sl) {
  sl
    // Canlıda görev akışları `buan/gorevler` üzerinden: Günlük Şans, İzle Kazan, Cevapla Kazan, Çek Kazan / Fikrin ile
    // Kazan (fotoğraf belge olarak yüklenir), adım, uygulama girişi, davet.
    ..registerLazySingleton<BuanTasksService>(() {
      if (!LiveFeatures.on(LiveDomain.buan)) return BuanTasksService(sl());
      final live = sl<DioClient>(instanceName: liveInstance);
      return LiveBuanTasksService(
        live,
        deviceId: () => installId(sl<CacheStore>()),
        stepSource: () => defaultTargetPlatform == TargetPlatform.iOS ? 'HEALTHKIT' : 'GOOGLE_FIT',
        uploader: LiveDocumentUploader(live),
        // Çıkışta ya da hesap değişince açık izleme / yarışma token'ları bırakılır.
        session: sl<SessionController>(),
        userId: () => sl<SessionController>().user?.id,
      );
    })
    ..registerLazySingleton<DailySpinRepository>(() => DailySpinRepositoryImpl(sl()))
    ..registerLazySingleton<WatchEarnRepository>(() => WatchEarnRepositoryImpl(sl()))
    ..registerLazySingleton<StepsRepository>(() => StepsRepositoryImpl(sl()))
    ..registerLazySingleton<QuizRepository>(() => QuizRepositoryImpl(sl()))
    ..registerLazySingleton<ReferralRepository>(() => ReferralRepositoryImpl(sl()))
    ..registerLazySingleton<PhotoReportRepository>(() => PhotoReportRepositoryImpl(sl()));
}
