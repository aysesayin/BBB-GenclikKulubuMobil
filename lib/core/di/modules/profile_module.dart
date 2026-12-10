import 'package:get_it/get_it.dart';

import '../../../data/repositories/contact_change_repository.dart';
import '../../../data/repositories/coupon_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../data/repositories/support_repository.dart';
import '../../../data/repositories/survey_repository.dart';
import '../../../data/services/auth_service.dart';
import '../../../data/services/coupon_service.dart';
import '../../../data/services/live/live_contact_change_service.dart';
import '../../../data/services/live/live_coupon_service.dart';
import '../../../data/services/live/live_profile_service.dart';
import '../../../data/services/live/live_support_service.dart';
import '../../../data/services/live/live_survey_service.dart';
import '../../../data/services/profile_service.dart';
import '../../../data/services/support_service.dart';
import '../../../data/services/survey_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../storage/secure_storage.dart';
import '../locator.dart';

/// profile özelliğinin service + repository kayıtları.
void registerProfileModule(GetIt sl) {
  final live = LiveFeatures.on(LiveDomain.profile);
  sl
    ..registerLazySingleton<ProfileService>(
      () => live ? LiveProfileService(
              sl<DioClient>(instanceName: liveInstance),
              authService: sl<AuthService>(),
              refreshToken: () => sl<SecureStorage>().refreshToken,
            ) : ProfileService(sl()),
    )
    ..registerLazySingleton<ProfileRepository>(() => ProfileRepositoryImpl(sl()))
    ..registerLazySingleton<CouponService>(() => live ? LiveCouponService(sl<DioClient>(instanceName: liveInstance)) : CouponService(sl()))
    ..registerLazySingleton<CouponRepository>(() => CouponRepositoryImpl(sl()))
    ..registerLazySingleton<SupportService>(
      () => LiveFeatures.on(LiveDomain.support) ? LiveSupportService(sl<DioClient>(instanceName: liveInstance)) : SupportService(sl()),
    )
    ..registerLazySingleton<SupportRepository>(() => SupportRepositoryImpl(sl()))
    ..registerLazySingleton<SurveyService>(
      () => LiveFeatures.on(LiveDomain.surveys) ? LiveSurveyService(sl<DioClient>(instanceName: liveInstance)) : SurveyService(sl()),
    )
    ..registerLazySingleton<SurveyRepository>(() => SurveyRepositoryImpl(sl()))
    // Yalnız canlıda çözülür (ayarlar ekranının canlı telefon/e-posta sheet'leri); mock tasarım akışı ProfileRepository'de.
    ..registerLazySingleton<LiveContactChangeService>(
      () => LiveContactChangeService(sl<DioClient>(instanceName: liveInstance), refreshToken: () => sl<SecureStorage>().refreshToken),
    )
    ..registerLazySingleton<ContactChangeRepository>(() => ContactChangeRepositoryImpl(sl()));
}
