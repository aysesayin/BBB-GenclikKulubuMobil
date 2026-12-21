import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

import '../../../data/repositories/child_link_repository.dart';
import '../../../data/services/child_link_service.dart';
import '../../../data/services/live/live_child_link_service.dart';
import '../../network/dio_client.dart';
import '../../network/live_features.dart';
import '../../services/oidc_browser_flow.dart';
import '../../session/child_access_controller.dart';
import '../../session/session_controller.dart';
import '../../storage/secure_storage.dart';
import '../locator.dart';

/// Çocuk profili B3: cihaz bağlama (kod/QR, "Bu cihazı çocuğa ata"). Erişim ve push DI'dan geç okunur.
void registerChildLinkModule(GetIt sl) {
  final live = LiveFeatures.on(LiveDomain.profile);
  sl
    ..registerLazySingleton<ChildLinkService>(
      () => live ? LiveChildLinkService(sl<DioClient>(instanceName: liveInstance)) : ChildLinkService(sl()),
    )
    ..registerLazySingleton<ChildLinkRepository>(
      () => ChildLinkRepositoryImpl(
        sl(),
        secure: sl<SecureStorage>(),
        session: sl<SessionController>(),
        refreshAccess: () => sl.isRegistered<ChildAccessController>() ? sl<ChildAccessController>().refresh() : Future.value(),
        reRegisterPush: ({refreshToken}) => pushService().reRegister(refreshToken: refreshToken),
        clearBrowserSession: () => sl.isRegistered<OidcBrowserFlow>() ? sl<OidcBrowserFlow>().signOut() : Future.value(),
        modelName: deviceModelName,
      ),
    );
  // Mock: kodla/atamayla açılan çocuk oturumu kapanınca erişim yine yetişkin fixture'ını okur.
  if (!live) {
    final session = sl<SessionController>();
    session.addListener(() {
      if (session.isGuest) MockChildSession.active = false;
    });
  }
}

/// `cihazAdi` için cihaz modeli (ör. "Pixel 7", "iPhone 15"); kişi adı değil. Android'de üretici adı modelde yoksa başa
/// eklenir ("Xiaomi 23129RAA4G"). Okunamazsa boş (çağıran genel ada düşer).
Future<String> deviceModelName() async {
  if (kIsWeb) return '';
  final info = DeviceInfoPlugin();
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      final a = await info.androidInfo;
      final maker = a.manufacturer.trim(), model = a.model.trim();
      if (maker.isEmpty || model.toLowerCase().startsWith(maker.toLowerCase())) return model;
      return '${maker[0].toUpperCase()}${maker.substring(1)} $model';
    case TargetPlatform.iOS:
      final i = await info.iosInfo;
      return i.modelName.trim().isNotEmpty ? i.modelName.trim() : i.model.trim();
    default:
      return '';
  }
}
