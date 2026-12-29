import 'package:get_it/get_it.dart';

import '../../../data/models/profile/child_access.dart';
import '../../../data/repositories/account_extras_repository.dart';
import '../../../data/repositories/consent_repository.dart';
import '../../../data/repositories/contact_change_repository.dart';
import '../../../data/repositories/coupon_repository.dart';
import '../../../data/repositories/exam_result_repository.dart';
import '../../../data/repositories/favorite_repository.dart';
import '../../../data/repositories/profile_picture_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../data/repositories/rating_repository.dart';
import '../../../data/repositories/support_repository.dart';
import '../../../data/repositories/survey_repository.dart';
import '../../../data/services/auth_service.dart';
import '../../../data/services/consent_service.dart';
import '../../../data/services/coupon_service.dart';
import '../../../data/services/favorite_service.dart';
import '../../../data/services/live/live_account_extra_service.dart';
import '../../../data/services/live/live_consent_service.dart';
import '../../../data/services/live/live_contact_change_service.dart';
import '../../../data/services/live/live_coupon_service.dart';
import '../../../data/services/live/live_exam_result_service.dart';
import '../../../data/services/live/live_favorite_service.dart';
import '../../../data/services/live/live_profile_picture_service.dart';
import '../../../data/services/live/live_profile_service.dart';
import '../../../data/services/live/live_rating_service.dart';
import '../../../data/services/live/live_support_service.dart';
import '../../../data/services/live/live_survey_service.dart';
import '../../../data/services/profile_picture_service.dart';
import '../../../data/services/profile_service.dart';
import '../../../data/services/rating_service.dart';
import '../../../data/services/support_service.dart';
import '../../../data/services/survey_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/child_access_controller.dart';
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
              childAccess: () => sl.isRegistered<ChildAccessController>() ? sl<ChildAccessController>().access : ChildAccess.adult,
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
    // Onaylarım + belge bağlantısı; mock'ta uç yok (ekranlar genel hata gösterir, başvuru kapısı atlanır).
    ..registerLazySingleton<ConsentService>(
      () => live ? LiveConsentService(sl<DioClient>(instanceName: liveInstance)) : const ConsentService(),
    )
    ..registerLazySingleton<ConsentRepository>(() => ConsentRepositoryImpl(sl()))
    // Program ve tesis detayındaki "Değerlendirmeler"; mock'ta bölüm gizli.
    ..registerLazySingleton<RatingService>(
      () => LiveFeatures.on(LiveDomain.ratings) ? LiveRatingService(sl<DioClient>(instanceName: liveInstance)) : const RatingService(),
    )
    ..registerLazySingleton<RatingRepository>(() => RatingRepositoryImpl(sl()))
    // Favorilerim: canlıda `favorilerim` + `favori` aç/kapa; mock'ta liste fixture'dan, aç/kapa istemcide.
    ..registerLazySingleton<FavoriteService>(
      () => live ? LiveFavoriteService(sl<DioClient>(instanceName: liveInstance)) : FavoriteService(sl()),
    )
    ..registerLazySingleton<FavoriteRepository>(() => FavoriteRepositoryImpl(sl()))
    // Yalnız canlıda çözülür (ayarlar ekranının canlı telefon/e-posta sheet'leri); mock tasarım akışı ProfileRepository'de.
    ..registerLazySingleton<LiveContactChangeService>(
      () => LiveContactChangeService(sl<DioClient>(instanceName: liveInstance), refreshToken: () => sl<SecureStorage>().refreshToken),
    )
    ..registerLazySingleton<ContactChangeRepository>(() => ContactChangeRepositoryImpl(sl()))
    // Yalnız canlıda çözülür: karne, bağlı giriş yöntemleri, nitelik başvuruları.
    ..registerLazySingleton<LiveAccountExtraService>(
      () => LiveAccountExtraService(sl<DioClient>(instanceName: liveInstance), refreshToken: () => sl<SecureStorage>().refreshToken),
    )
    ..registerLazySingleton<AccountExtrasRepository>(() => AccountExtrasRepositoryImpl(sl()))
    // Yalnız canlıda çözülür: sınav sonuçlarım.
    ..registerLazySingleton<LiveExamResultService>(() => LiveExamResultService(sl<DioClient>(instanceName: liveInstance)))
    ..registerLazySingleton<ExamResultRepository>(() => ExamResultRepositoryImpl(sl()))
    // Profil görseli: canlıda `auth/bursa-hesap/profil/gorsel*`, mock'ta fixture + bellek.
    ..registerLazySingleton<ProfilePictureService>(
      () => live
          ? LiveProfilePictureService(sl<DioClient>(instanceName: liveInstance), refreshToken: () => sl<SecureStorage>().refreshToken)
          : ProfilePictureService(sl()),
    )
    ..registerLazySingleton<ProfilePictureRepository>(() => ProfilePictureRepositoryImpl(sl()));
}
