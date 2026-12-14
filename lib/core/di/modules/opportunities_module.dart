import 'package:get_it/get_it.dart';

import '../../../data/repositories/card_repository.dart';
import '../../../data/repositories/firm_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../../data/services/card_service.dart';
import '../../../data/services/firm_service.dart';
import '../../../data/services/live/live_card_service.dart';
import '../../../data/services/live/live_firm_service.dart';
import '../../../data/services/live/live_opportunity_service.dart';
import '../../../data/services/opportunity_service.dart';
import '../../../features/map/location/location_provider.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../session/session_controller.dart';
import '../locator.dart';

/// Fırsatlar (C) + Kartım/QR (D) özelliklerinin service + repository kayıtları.
// Not: Kartım için ayrı modül dosyası yok; entegratör isterse `card_module.dart`'a taşıyabilir.
void registerOpportunitiesModule(GetIt sl) {
  sl
    ..registerLazySingleton<OpportunityService>(
      () => LiveFeatures.on(LiveDomain.opportunities)
          ? LiveOpportunityService(
              sl<DioClient>(instanceName: liveInstance),
              cache: sl(),
              location: GeolocatorLocationProvider.grantedLastKnown,
              askLocation: _askLocation,
            )
          : OpportunityService(sl()),
    )
    ..registerLazySingleton<OpportunityRepository>(() => OpportunityRepositoryImpl(sl()))
    ..registerLazySingleton<CardService>(
      () => LiveFeatures.on(LiveDomain.card) ? LiveCardService(sl<DioClient>(instanceName: liveInstance)) : CardService(sl()),
    )
    // Canlı kart kodu 60 sn'de geçersizleşir: çevrimdışıyken son kod gösterilmez.
    ..registerLazySingleton<CardRepository>(() => CardRepositoryImpl(sl(), sl(), keepOfflinePin: !LiveFeatures.on(LiveDomain.card)))
    // Firma paneli (iş ortağı yetkilisi, `firma/*`): Fırsatlar modülünün parçası.
    ..registerLazySingleton<FirmService>(
      () => LiveFeatures.on(LiveDomain.opportunities) ? LiveFirmService(sl<DioClient>(instanceName: liveInstance)) : const FirmService(),
    )
    ..registerLazySingleton<FirmRepository>(
      () => FirmRepositoryImpl(sl(), session: sl<SessionController>(), userId: () => sl<SessionController>().user?.id),
    );
}

/// "Yakınımda" süzgeci: gerekirse izin ister, anlık konumu okur. İzin yok / servis kapalı → null.
Future<(double, double)?> _askLocation() async {
  final r = await const GeolocatorLocationProvider().current();
  final p = r.position;
  return r.isOk && p != null ? (p.latitude, p.longitude) : null;
}
