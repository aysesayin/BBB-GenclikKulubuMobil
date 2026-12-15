import 'package:get_it/get_it.dart';

import '../../../data/repositories/catalog_repository.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/map_repository.dart';
import '../../../data/repositories/place_repository.dart';
import '../../../data/services/catalog_service.dart';
import '../../../data/services/event_service.dart';
import '../../../data/services/live/live_catalog_service.dart';
import '../../../data/services/live/live_event_service.dart';
import '../../../data/services/live/live_map_service.dart';
import '../../../data/services/live/live_place_service.dart';
import '../../../data/services/map_service.dart';
import '../../../data/services/place_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/session_controller.dart';
import '../locator.dart';

/// G · Etkinlikler ve Keşif: etkinlik, harita ve yer/tesis service + repository kayıtları.
void registerEventsModule(GetIt sl) {
  sl
    ..registerLazySingleton<EventService>(
      () => LiveFeatures.on(LiveDomain.events)
          ? LiveEventService(
              sl<DioClient>(instanceName: liveInstance),
              isAuthenticated: () => sl<SessionController>().isAuthenticated,
            )
          : EventService(sl()),
    )
    ..registerLazySingleton<EventRepository>(() => EventRepositoryImpl(sl()))
    ..registerLazySingleton<MapService>(
      () => LiveFeatures.on(LiveDomain.content) ? LiveMapService(sl<DioClient>(instanceName: liveInstance)) : MapService(sl()),
    )
    ..registerLazySingleton<MapRepository>(() => MapRepositoryImpl(sl()))
    ..registerLazySingleton<PlaceService>(
      () => LiveFeatures.on(LiveDomain.content)
          ? LivePlaceService(
              sl<DioClient>(instanceName: liveInstance),
              isAuthenticated: () => sl<SessionController>().isAuthenticated,
            )
          : PlaceService(sl()),
    )
    ..registerLazySingleton<PlaceRepository>(() => PlaceRepositoryImpl(sl()))
    // Katalog: program dersleri, eğitmen profili, genel takvim.
    ..registerLazySingleton<CatalogService>(
      () => LiveFeatures.on(LiveDomain.events) ? LiveCatalogService(sl<DioClient>(instanceName: liveInstance)) : CatalogService(sl()),
    )
    ..registerLazySingleton<CatalogRepository>(() => CatalogRepositoryImpl(sl()));
}
