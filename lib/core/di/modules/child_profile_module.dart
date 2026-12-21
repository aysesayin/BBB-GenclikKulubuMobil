import 'package:get_it/get_it.dart';

import '../../../data/repositories/child_profile_repository.dart';
import '../../../data/services/child_profile_service.dart';
import '../../../data/services/live/live_child_profile_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/child_access_controller.dart';
import '../../session/session_controller.dart';
import '../../storage/cache_store.dart';
import '../../storage/secure_storage.dart';
import '../locator.dart';

/// Çocuk profili (B1 erişim, B2 çıkış): service + repository + oturumun erişim durumu ([ChildAccessController]; `GenclikApp` başlatır).
void registerChildProfileModule(GetIt sl) {
  final live = LiveFeatures.on(LiveDomain.profile);
  sl
    ..registerLazySingleton<ChildProfileService>(
      () => live ? LiveChildProfileService(sl<DioClient>(instanceName: liveInstance)) : ChildProfileService(sl()),
    )
    ..registerLazySingleton<ChildProfileRepository>(() => ChildProfileRepositoryImpl(sl(), secure: sl<SecureStorage>()))
    ..registerLazySingleton<ChildAccessController>(
      () => ChildAccessController(
        session: sl<SessionController>(),
        fetch: () => sl<ChildProfileRepository>().access(),
        cache: sl<CacheStore>(),
      ),
    );
}
