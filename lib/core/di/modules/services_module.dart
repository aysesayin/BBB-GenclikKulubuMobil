import 'package:get_it/get_it.dart';

import '../../../data/repositories/application_repository.dart';
import '../../../data/repositories/cart_repository.dart';
import '../../../data/repositories/facility_repository.dart';
import '../../../data/services/application_service.dart';
import '../../../data/services/cart_payment_launcher.dart';
import '../../../data/services/cart_service.dart';
import '../../../data/services/facility_service.dart';
import '../../../data/services/live/live_application_service.dart';
import '../../../data/services/live/live_cart_service.dart';
import '../../../data/services/live/live_facility_service.dart';
import '../../../data/services/live/live_payment_launcher.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/session_controller.dart';
import '../locator.dart';

/// services özelliğinin service + repository kayıtları.
void registerServicesModule(GetIt sl) {
  final live = LiveFeatures.on(LiveDomain.services);
  sl
    ..registerLazySingleton<LivePaymentTracker>(LivePaymentTracker.new)
    ..registerLazySingleton<FacilityService>(
      () => live ? LiveFacilityService(sl<DioClient>(instanceName: liveInstance)) : FacilityService(sl()),
    )
    ..registerLazySingleton<FacilityRepository>(() => FacilityRepositoryImpl(sl()))
    ..registerLazySingleton<CartService>(
      () => live
          ? LiveCartService(
              sl<DioClient>(instanceName: liveInstance),
              tracker: sl(),
              currentUserId: () => sl<SessionController>().user?.id,
            )
          : CartService(sl()),
    )
    ..registerLazySingleton<CartRepository>(() => CartRepositoryImpl(sl()))
    ..registerLazySingleton<PaymentLauncher>(
      () => live ? LivePaymentLauncher(sl<DioClient>(instanceName: liveInstance), tracker: sl()) : const UrlPaymentLauncher(),
    )
    ..registerLazySingleton<ApplicationService>(
      () => live ? LiveApplicationService(sl<DioClient>(instanceName: liveInstance), tracker: sl()) : ApplicationService(sl()),
    )
    ..registerLazySingleton<ApplicationRepository>(() => ApplicationRepositoryImpl(sl()));
}
