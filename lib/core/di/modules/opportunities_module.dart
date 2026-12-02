import 'package:get_it/get_it.dart';

import '../../../data/repositories/card_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../../data/services/card_service.dart';
import '../../../data/services/live/live_card_service.dart';
import '../../../data/services/opportunity_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../locator.dart';

/// Fırsatlar (C) + Kartım/QR (D) özelliklerinin service + repository kayıtları.
// Not: Kartım için ayrı modül dosyası yok; entegratör isterse `card_module.dart`'a taşıyabilir.
void registerOpportunitiesModule(GetIt sl) {
  sl
    ..registerLazySingleton<OpportunityService>(() => OpportunityService(sl()))
    ..registerLazySingleton<OpportunityRepository>(() => OpportunityRepositoryImpl(sl()))
    ..registerLazySingleton<CardService>(
      () => LiveFeatures.on(LiveDomain.card) ? LiveCardService(sl<DioClient>(instanceName: liveInstance)) : CardService(sl()),
    )
    // Canlı kart kodu 60 sn'de geçersizleşir: çevrimdışıyken son kod gösterilmez.
    ..registerLazySingleton<CardRepository>(() => CardRepositoryImpl(sl(), sl(), keepOfflinePin: !LiveFeatures.on(LiveDomain.card)));
}
