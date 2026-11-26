import 'package:get_it/get_it.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/interests_repository.dart';
import '../../../data/services/auth_service.dart';
import '../../../data/services/interests_service.dart';
import '../../../data/services/live/live_auth_service.dart';
import '../../../features/auth/biometric_authenticator.dart';
import '../../../features/onboarding/permission_gateway.dart';
import '../locator.dart';

/// Giriş akışı (onboarding + auth) service + repository kayıtları.
void registerOnboardingModule(GetIt sl) {
  sl
    ..registerLazySingleton<AuthService>(
      () => ApiConfig.isLive
          ? LiveAuthService(
              sl<DioClient>(instanceName: liveInstance),
              browser: sl(),
              secure: sl(),
            )
          : AuthService(sl()),
    )
    ..registerLazySingleton<AuthRepository>(() => AuthRepositoryImpl(sl(), sl()))
    ..registerLazySingleton<InterestsService>(() => InterestsService(sl()))
    ..registerLazySingleton<InterestsRepository>(() => InterestsRepositoryImpl(sl()))
    ..registerLazySingleton<BiometricAuthenticator>(LocalBiometricAuthenticator.new)
    ..registerLazySingleton<PermissionGateway>(DevicePermissionGateway.new);
}
