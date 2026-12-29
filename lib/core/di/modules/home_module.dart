import 'package:get_it/get_it.dart';

import '../../../data/models/home/home_items.dart';
import '../../../data/repositories/content_repository.dart';
import '../../../data/repositories/home_repository.dart';
import '../../../data/repositories/interests_repository.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../../data/repositories/search_repository.dart';
import '../../../data/repositories/story_repository.dart';
import '../../../data/services/content_service.dart';
import '../../../data/services/home_service.dart';
import '../../../data/services/live/live_content_service.dart';
import '../../../data/services/live/live_home_service.dart';
import '../../../data/services/live/live_interests_service.dart';
import '../../../data/services/live/live_notification_service.dart';
import '../../../data/services/live/live_search_service.dart';
import '../../../data/services/live/live_story_service.dart';
import '../../../data/services/notification_service.dart';
import '../../../data/services/search_service.dart';
import '../../../data/services/story_service.dart';
import '../../../features/home/home_layout_controller.dart';
import '../../../features/map/location/location_provider.dart';
import '../../../features/notifications/unread_notifications.dart';
import '../../network/api_endpoints.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/session_controller.dart';
import '../../storage/cache_store.dart';
import '../../theme/locale_controller.dart';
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
              stories: () => switch (sl<StoryService>()) {
                final LiveStoryService s => s.ring(),
                _ => Future.value(const <HomeStory>[]),
              },
            )
          : HomeService(sl()),
    )
    ..registerLazySingleton<HomeRepository>(() => HomeRepositoryImpl(sl()))
    ..registerLazySingleton<SearchService>(
      () => LiveFeatures.on(LiveDomain.content) ? LiveSearchService(sl<DioClient>(instanceName: liveInstance)) : SearchService(sl()),
    )
    ..registerLazySingleton<SearchRepository>(
      () => SearchRepositoryImpl(sl(), sl(), currentUserId: () => sl<SessionController>().user?.id),
    )
    ..registerLazySingleton<ContentService>(
      () => LiveFeatures.on(LiveDomain.content)
          ? LiveContentService(sl<DioClient>(instanceName: liveInstance), language: () => sl<LocaleController>().code)
          : ContentService(sl()),
    )
    ..registerLazySingleton<ContentRepository>(() => ContentRepositoryImpl(sl(), sl()))
    ..registerLazySingleton<NotificationService>(
      () => LiveFeatures.on(LiveDomain.notifications)
          ? LiveNotificationService(sl<DioClient>(instanceName: liveInstance), cache: sl())
          : NotificationService(sl()),
    )
    ..registerLazySingleton<NotificationRepository>(() => NotificationRepositoryImpl(sl()))
    ..registerLazySingleton<UnreadNotifications>(() => UnreadNotifications(sl(), session: sl()), dispose: (u) => u.dispose())
    ..registerLazySingleton<StoryService>(
      () => LiveFeatures.on(LiveDomain.content)
          ? LiveStoryService(
              sl<DioClient>(instanceName: liveInstance),
              cache: sl(),
              language: () => sl<LocaleController>().code,
              signedIn: () => !sl<SessionController>().isGuest,
              // Hesaptaki seçim; misafirde ya da okunamazsa (uç yayında değil) kayıttan önce seçilip bekleyen alanlar.
              interests: () async {
                final interests = sl<InterestsRepository>();
                final ids = sl<SessionController>().isGuest ? null : (await interests.mine()).dataOrNull;
                return LiveInterestsService.codesOf(ids ?? interests.held).toSet();
              },
            )
          : StoryService(sl()),
    )
    ..registerLazySingleton<StoryRepository>(() => StoryRepositoryImpl(sl()));
  // Keşfet düzeni yalnız canlı sunucuda var; kayıtlı değilken sayfa kendi sırasıyla çizilir.
  if (LiveFeatures.on(LiveDomain.content)) {
    sl.registerLazySingleton<HomeLayoutController>(
      () => HomeLayoutController(
        sl<CacheStore>(),
        () => sl<DioClient>(instanceName: liveInstance).get(LiveEndpoints.homeLayout, parse: Json.map),
      ),
    );
  }
}
