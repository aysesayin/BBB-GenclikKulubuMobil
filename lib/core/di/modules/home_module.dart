import 'package:get_it/get_it.dart';

import '../../../data/repositories/home_repository.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../../data/repositories/search_repository.dart';
import '../../../data/repositories/story_repository.dart';
import '../../../data/services/home_service.dart';
import '../../../data/services/live/live_home_service.dart';
import '../../../data/services/live/live_notification_service.dart';
import '../../../data/services/live/live_search_service.dart';
import '../../../data/services/notification_service.dart';
import '../../../data/services/search_service.dart';
import '../../../data/services/story_service.dart';
import '../../../features/map/location/location_provider.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../locator.dart';

/// Keşfet (B) özelliğinin service + repository kayıtları: home, arama, bildirim, hikâye.
void registerHomeModule(GetIt sl) {
  sl
    ..registerLazySingleton<HomeService>(
      () => LiveFeatures.on(LiveDomain.content)
          ? LiveHomeService.withSession(
              sl<DioClient>(instanceName: liveInstance),
              session: sl(),
              notifications: sl(),
              location: GeolocatorLocationProvider.grantedLastKnown,
            )
          : HomeService(sl()),
    )
    ..registerLazySingleton<HomeRepository>(() => HomeRepositoryImpl(sl()))
    ..registerLazySingleton<SearchService>(
      () => LiveFeatures.on(LiveDomain.content) ? LiveSearchService(sl<DioClient>(instanceName: liveInstance)) : SearchService(sl()),
    )
    ..registerLazySingleton<SearchRepository>(() => SearchRepositoryImpl(sl(), sl()))
    ..registerLazySingleton<NotificationService>(
      () => LiveFeatures.on(LiveDomain.notifications)
          ? LiveNotificationService(sl<DioClient>(instanceName: liveInstance), cache: sl())
          : NotificationService(sl()),
    )
    ..registerLazySingleton<NotificationRepository>(() => NotificationRepositoryImpl(sl()))
    ..registerLazySingleton<StoryService>(() => StoryService(sl()))
    ..registerLazySingleton<StoryRepository>(() => StoryRepositoryImpl(sl()));
}
