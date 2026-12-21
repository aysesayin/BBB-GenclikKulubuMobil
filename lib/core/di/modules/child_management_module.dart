import 'package:get_it/get_it.dart';

import '../../../data/repositories/child_management_repository.dart';
import '../../../data/services/child_management_service.dart';
import '../../../data/services/live/live_child_management_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../locator.dart';

/// Çocuk profili B4: velinin çocuk yönetimi (özet, cihazlar, çıkış istekleri, izinler, PIN).
void registerChildManagementModule(GetIt sl) {
  final live = LiveFeatures.on(LiveDomain.profile);
  sl
    ..registerLazySingleton<ChildManagementService>(
      () => live ? LiveChildManagementService(sl<DioClient>(instanceName: liveInstance)) : ChildManagementService(sl()),
    )
    ..registerLazySingleton<ChildManagementRepository>(() => ChildManagementRepositoryImpl(sl()));
}
