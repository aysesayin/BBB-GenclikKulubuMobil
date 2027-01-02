import 'package:get_it/get_it.dart';

import '../../../data/repositories/application_repository.dart';
import '../../../data/repositories/cart_repository.dart';
import '../../../data/repositories/facility_repository.dart';
import '../../../data/repositories/invoice_repository.dart';
import '../../../data/repositories/payment_repository.dart';
import '../../../data/repositories/project_repository.dart';
import '../../../data/repositories/training_repository.dart';
import '../../../data/services/application_service.dart';
import '../../../data/services/cart_payment_launcher.dart';
import '../../../data/services/cart_service.dart';
import '../../../data/services/facility_service.dart';
import '../../../data/services/invoice_service.dart';
import '../../../data/services/live/live_application_service.dart';
import '../../../data/services/live/live_cart_service.dart';
import '../../../data/services/live/live_facility_service.dart';
import '../../../data/services/live/live_invoice_service.dart';
import '../../../data/services/live/live_payment_service.dart';
import '../../../data/services/live/live_project_service.dart';
import '../../../data/services/live/live_training_service.dart';
import '../../../data/services/payment_service.dart';
import '../../../data/services/project_service.dart';
import '../../../data/services/training_service.dart';
import '../../../features/services/payment/payment_launcher.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/session_controller.dart';
import '../../storage/secure_storage.dart';
import '../locator.dart';

/// services özelliğinin service + repository kayıtları.
void registerServicesModule(GetIt sl) {
  final live = LiveFeatures.on(LiveDomain.services);
  sl
    ..registerLazySingleton<FacilityService>(
      () => live
          ? LiveFacilityService(
              sl<DioClient>(instanceName: liveInstance),
              isAuthenticated: () => sl<SessionController>().isAuthenticated,
            )
          : FacilityService(sl()),
    )
    ..registerLazySingleton<FacilityRepository>(() => FacilityRepositoryImpl(sl()))
    ..registerLazySingleton<ProjectService>(
      () => live ? LiveProjectService(sl<DioClient>(instanceName: liveInstance)) : const ProjectService(),
    )
    ..registerLazySingleton<ProjectRepository>(() => ProjectRepositoryImpl(sl()))
    ..registerLazySingleton<CartService>(
      () => live
          ? LiveCartService(
              sl<DioClient>(instanceName: liveInstance),
              currentUserId: () => sl<SessionController>().user?.id,
            )
          : CartService(sl()),
    )
    ..registerLazySingleton<CartRepository>(() => CartRepositoryImpl(sl()))
    ..registerLazySingleton<PaymentService>(
      () => live ? LivePaymentService(sl<DioClient>(instanceName: liveInstance)) : MockPaymentService(sl()),
    )
    ..registerLazySingleton<PaymentRepository>(() => PaymentRepositoryImpl(sl()))
    // Faturalar ve fatura adresi.
    ..registerLazySingleton<InvoiceService>(
      () => live
          ? LiveInvoiceService(sl<DioClient>(instanceName: liveInstance), refreshToken: () => sl<SecureStorage>().refreshToken)
          : const InvoiceService(),
    )
    ..registerLazySingleton<InvoiceRepository>(() => InvoiceRepositoryImpl(sl()))
    ..registerLazySingleton<PaymentLauncher>(() => const ScreenPaymentLauncher())
    ..registerLazySingleton<ApplicationService>(
      () => live ? LiveApplicationService(sl<DioClient>(instanceName: liveInstance)) : ApplicationService(sl()),
    )
    ..registerLazySingleton<ApplicationRepository>(() => ApplicationRepositoryImpl(sl()))
    // Antrenman branşları ve Aidatlarım.
    ..registerLazySingleton<TrainingService>(
      () => live ? LiveTrainingService(sl<DioClient>(instanceName: liveInstance)) : TrainingService(sl()),
    )
    ..registerLazySingleton<TrainingRepository>(() => TrainingRepositoryImpl(sl()));
}
