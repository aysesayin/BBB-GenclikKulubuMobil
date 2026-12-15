import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/di/locator.dart';
import 'core/network/api_endpoints.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/crash_reporter.dart';
import 'core/services/push/push_service.dart';
import 'core/session/session_controller.dart';

/// Flavor'lar: `--dart-define=ENV=dev|staging|prod` ve `--dart-define=BACKEND=live|mock|local`.
/// Varsayılan **canlı** (genclik.bursa.bel.tr). Mock (assets/mock/*.json) yalnız açıkça istenirse:
/// `BACKEND=mock` ya da eski kısayol `MOCK=true` (`MOCK=false` = yerel .NET backend).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const env = String.fromEnvironment('ENV', defaultValue: 'dev');
  ApiConfig.env = AppEnv.values.firstWhere((e) => e.name == env, orElse: () => AppEnv.dev);
  // Canlı modda karşılığı olmayan alanlar mock'a DÜŞMEZ; bölüm çizilmez ya da boş durum gösterilir.
  const backend = String.fromEnvironment('BACKEND');
  ApiConfig.backend = switch (backend) {
    'live' => ApiBackend.live,
    'local' => ApiBackend.local,
    'mock' => ApiBackend.mock,
    _ when const bool.hasEnvironment('MOCK') => const bool.fromEnvironment('MOCK') ? ApiBackend.mock : ApiBackend.local,
    _ => ApiBackend.live,
  };
  ApiConfig.useMock = ApiConfig.backend == ApiBackend.mock;
  // Sürüm derlemesinde debugPrint cihaz günlüğüne (logcat / Console) yazmaz: hata metinleri adres, kimlik ya da sunucu
  // yanıtı taşıyabilir ve günlüğü cihaza bağlanan başka araçlar da okur. Geliştirme ve profil derlemesi etkilenmez.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  // İkonlar renk ve çizgi kalınlığı gömülü SVG metinleri (AppIcon / SvgArt): her renk çeşidi ayrı önbellek kaydı.
  // Varsayılan 100 kayıt dolunca ikon her çizimde yeniden ayrıştırılır (sürümde ayrı bir isolate açılır, ikon bir
  // kare geç belirir). Kayıtlar küçük ikili veridir; 500 kayıt birkaç MB'ı geçmez.
  svg.cache.maximumSize = 500;

  // Birbirini beklemeyen açılış işleri aynı anda (açılış ekranında geçen süre kısalır).
  await Future.wait([
    initializeDateFormatting('tr'),
    initializeDateFormatting('en'),
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    setupLocator(),
  ]);
  installCrashHandlers(sl<CrashReporter>());
  // Oturum ve bağlantı durumu ilk kareyi beklemez. Güvenli depo okuması (Android Keystore, ilk açılışta RSA anahtarı
  // üretimi) eski cihazlarda saniyeyi bulur ve bu sürede sistemin açılış logosu ekranda kalırdı. İkisi burada başlar;
  // splash süren geri yüklemeyi bekler, yönü oturum çözülünce seçer (çözülene kadar koruma splash'te bırakır, bkz.
  // app_router `_guard`; deep link kapalı, açılış hep splash'ten). Oturumu dinleyenler (push, BU'AN) değişimi alır.
  unawaited(sl<SessionController>().restore());
  unawaited(sl<ConnectivityService>().start());
  // Push (FCM): beklenmez; splash, kapalıyken dokunulan bildirimi takeLaunchRoute ile alır.
  unawaited(sl<PushService>().start());

  runApp(const GenclikApp());
}
