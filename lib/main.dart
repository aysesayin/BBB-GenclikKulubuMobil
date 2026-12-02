import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/di/locator.dart';
import 'core/network/api_endpoints.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/crash_reporter.dart';
import 'core/session/session_controller.dart';

/// Flavor'lar: `--dart-define=ENV=dev|staging|prod` ve `--dart-define=BACKEND=live|mock|local`.
/// Varsayılan **canlı** (genclik.bursa.bel.tr). Mock (assets/mock/*.json) yalnız açıkça istenirse:
/// `BACKEND=mock` ya da eski kısayol `MOCK=true` (`MOCK=false` = yerel .NET backend).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const env = String.fromEnvironment('ENV', defaultValue: 'dev');
  ApiConfig.env = AppEnv.values.firstWhere((e) => e.name == env, orElse: () => AppEnv.dev);
  // Canlı modda karşılığı olmayan alanlar mock'a DÜŞMEZ; ekran "Çok yakında" / boş durum gösterir.
  const backend = String.fromEnvironment('BACKEND');
  ApiConfig.backend = switch (backend) {
    'live' => ApiBackend.live,
    'local' => ApiBackend.local,
    'mock' => ApiBackend.mock,
    _ when const bool.hasEnvironment('MOCK') => const bool.fromEnvironment('MOCK') ? ApiBackend.mock : ApiBackend.local,
    _ => ApiBackend.live,
  };
  ApiConfig.useMock = ApiConfig.backend == ApiBackend.mock;

  await Future.wait([
    initializeDateFormatting('tr'),
    initializeDateFormatting('en'),
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
  ]);
  await setupLocator();
  installCrashHandlers(sl<CrashReporter>());
  await sl<ConnectivityService>().start();
  // Deep link ile splash atlansa da oturum hazır olsun (splash ayrıca yapılandırmayı yükler).
  await sl<SessionController>().restore();

  runApp(const GenclikApp());
}
