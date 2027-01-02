import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

import '../../data/repositories/app_repository.dart';
import '../../data/repositories/notification_repository.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/services/app_service.dart';
import '../../data/services/live/live_app_service.dart';
import '../../data/services/live/live_device_service.dart';
import '../../features/notifications/unread_notifications.dart';
import '../../features/theme_strip/theme_strip_controller.dart';
import '../base/base_view_model.dart';
import '../network/api_endpoints.dart';
import '../network/api_result.dart';
import '../network/child_profile_codes.dart';
import '../network/dio_client.dart';
import '../network/interceptors/auth_interceptor.dart';
import '../network/interceptors/child_access_interceptor.dart';
import '../network/interceptors/error_interceptor.dart';
import '../network/interceptors/logging_interceptor.dart';
import '../network/interceptors/mock_interceptor.dart';
import '../network/interceptors/refresh_interceptor.dart';
import '../network/live_dio.dart';
import '../network/token_refresher.dart';
import '../router/navigator_keys.dart';
import '../services/analytics_service.dart';
import '../services/connectivity_service.dart';
import '../services/crash_reporter.dart';
import '../services/live_crash_reporter.dart';
import '../services/oidc_browser_flow.dart';
import '../services/push/push_config.dart';
import '../services/push/push_service.dart';
import '../session/child_access_controller.dart';
import '../session/session_controller.dart';
import '../storage/cache_store.dart';
import '../storage/secure_storage.dart';
import '../theme/app_icon_controller.dart';
import '../theme/locale_controller.dart';
import '../theme/theme_color_controller.dart';
import '../theme/theme_controller.dart';
import '../theme/ui_prefs_controller.dart';
import 'modules/buan_module.dart';
import 'modules/buan_tasks_module.dart';
import 'modules/child_link_module.dart';
import 'modules/child_management_module.dart';
import 'modules/child_profile_module.dart';
import 'modules/events_module.dart';
import 'modules/games_module.dart';
import 'modules/home_module.dart';
import 'modules/onboarding_module.dart';
import 'modules/opportunities_module.dart';
import 'modules/profile_module.dart';
import 'modules/services_module.dart';

/// Servis bulucu. ViewModel'ler kayıtlı DEĞİLDİR; görünüm kendi ViewModel'ini
/// `ChangeNotifierProvider(create: (_) => XViewModel(sl<XRepository>()))` ile kurar.
final sl = GetIt.instance;

/// Canlı API istemcisinin get_it adı: `sl<DioClient>(instanceName: liveInstance)`.
const liveInstance = 'live';

/// Alan canlıya bağlıysa canlı istemci, değilse mock/yerel istemci.
DioClient clientFor(GetIt sl, {required bool live}) => live ? sl<DioClient>(instanceName: liveInstance) : sl<DioClient>();

/// Push servisi; kayıtlı değilse (ör. ekran testleri) kapalı servis.
PushService pushService() => sl.isRegistered<PushService>() ? sl<PushService>() : const DisabledPushService();

Future<void> setupLocator() async {
  final cache = await CacheStore.create();
  sl
    ..registerSingleton<CacheStore>(cache)
    // Depo hataları çökme raporuna gider (okuma hatası uygulamayı düşürmez, bkz. SecureStorage).
    ..registerSingleton<SecureStorage>(
      SecureStorage()..onError = (e, s) => unawaited(sl<CrashReporter>().record(e, s, reason: 'secure-storage')),
    )
    ..registerSingleton<ThemeController>(ThemeController(cache))
    // Site teması (panel) canlıda AppService'ten okunur; ilk okuma GenclikApp açılışında.
    ..registerSingleton<ThemeColorController>(
      ThemeColorController(
        cache,
        fetchSite: ApiConfig.isLive
            ? () async => switch (await sl<AppService>().siteTheme()) {
                  Success(:final data) => data,
                  Failure() => null,
                }
            : null,
      ),
    )
    // Uygulama ikonu (panel ya da kişinin seçimi); açılışta GenclikApp panelinkini okuyup telefona bildirir.
    ..registerSingleton<AppIconController>(
      AppIconController(
        cache,
        fetchSite: ApiConfig.isLive
            ? () async => switch (await sl<AppService>().siteAppIcon()) {
                  Success(:final data) => data,
                  Failure() => null,
                }
            : null,
      ),
    )
    // Panelde zamanlanan temanın ana sayfa şeridi.
    ..registerSingleton<ThemeStripController>(
      ThemeStripController(cache, fetch: ApiConfig.isLive ? () => sl<AppService>().siteThemeStrip() : null),
    )
    ..registerSingleton<UiPrefsController>(UiPrefsController(cache))
    ..registerSingleton<LocaleController>(LocaleController(cache))
    ..registerSingleton<AnalyticsService>(DebugAnalyticsService())
    // Canlı pakette yakalanmamış hatalar kendi sunucumuza bildirilir (oturumsuz istemci: bildirim anonim); geliştirme
    // ve mock derlemesinde yalnız konsola yazılır.
    ..registerSingleton<CrashReporter>(
      ApiConfig.isLive && !kDebugMode
          ? LiveCrashReporter(dio: Dio(DioClient.baseOptions().copyWith(baseUrl: ApiConfig.liveBaseUrl)))
          : DebugCrashReporter(),
    )
    ..registerSingleton<ConnectivityService>(ConnectivityService());
  sl.registerSingleton<SessionController>(SessionController(secure: sl(), cache: cache));
  _clearScreenMemoOnChange(sl<SessionController>(), sl<LocaleController>());

  final dio = Dio(DioClient.baseOptions());
  // Yenileme kendi Dio'suyla (bkz. TokenRefresher); mock / yerel uçları aynı yoldan yanıtlansın diye MockInterceptor'lı.
  final refresher = TokenRefresher(
    dio: Dio(DioClient.baseOptions())..interceptors.addAll([if (kDebugMode) LoggingInterceptor(), MockInterceptor()]),
    secure: sl(),
    path: ApiEndpoints.refreshToken,
    envelope: true,
    onRejected: sl<SessionController>().signOut,
    onRejectReason: sl<SessionController>().noteRejection,
  );
  String language() => sl<LocaleController>().code;
  // 403 `cocuk.izin_kapali` → çocuk erişimi yenilenir (controller modülde, istemciden sonra kaydedilir).
  void childPermissionOff() {
    if (sl.isRegistered<ChildAccessController>()) sl<ChildAccessController>().onPermissionOff();
  }

  // 403 `cocuk.veli_gerekli` / `izin_kapali`: GET dışı işlemde "Velinin işi" kutusu (ChildRestrictionListener).
  void childRestricted(ChildRestriction r) {
    if (sl.isRegistered<ChildAccessController>()) sl<ChildAccessController>().onRestricted(r);
  }

  dio.interceptors.addAll([
    AuthInterceptor(sl(), language: language),
    if (kDebugMode) LoggingInterceptor(),
    MockInterceptor(),
    ErrorInterceptor(),
    ChildAccessInterceptor(onPermissionOff: childPermissionOff, onRestricted: childRestricted),
    RefreshInterceptor(dio: dio, secure: sl(), refresher: refresher),
  ]);
  // Saklanan yanıtlar kişiye göre ayrılır (personele özel program, mobil-program-kayit §7).
  String? cacheOwner() => sl<SessionController>().isAuthenticated ? sl<SessionController>().user?.id : null;
  sl
    ..registerSingleton<Dio>(dio)
    ..registerSingleton<DioClient>(DioClient(dio: dio, cache: cache, cacheOwner: cacheOwner));

  // Canlı API istemcisi (zarfsız, Türkçe uçlar). Mock Dio'su eşlenmemiş alanlar için kalır.
  if (ApiConfig.isLive) {
    final live = createLiveDio(
      baseUrl: ApiConfig.liveBaseUrl,
      secure: sl(),
      session: sl(),
      language: language,
      onChildPermissionOff: childPermissionOff,
      onChildRestricted: childRestricted,
    );
    sl
      ..registerSingleton<Dio>(live, instanceName: liveInstance)
      ..registerSingleton<DioClient>(
        DioClient(dio: live, cache: cache, envelope: false, cacheOwner: cacheOwner),
        instanceName: liveInstance,
      )
      // Bursa Hesabı girişi uygulama içi pencerede; dönüş (mobil kanal ya da sitenin dönüşü) orada yakalanır.
      ..registerLazySingleton<OidcBrowserFlow>(
        () => WebViewOidcBrowserFlow(
          navigatorKey: rootNavigatorKey,
          returnUrls: ApiConfig.oidcReturnUrls,
        ),
      );
  }
  sl
    ..registerLazySingleton<AppService>(
      () => ApiConfig.isLive ? LiveAppService(sl<DioClient>(instanceName: liveInstance)) : AppService(sl()),
    )
    ..registerLazySingleton<AppRepository>(() => AppRepositoryImpl(sl()));

  // Özellik modülleri (her biri kendi service + repository kayıtlarını yapar).
  registerOnboardingModule(sl);
  registerHomeModule(sl);
  registerOpportunitiesModule(sl);
  registerBuanModule(sl);
  registerBuanTasksModule(sl);
  registerGamesModule(sl);
  registerEventsModule(sl);
  registerServicesModule(sl);
  registerProfileModule(sl);
  registerChildProfileModule(sl);
  registerChildLinkModule(sl);
  registerChildManagementModule(sl);
  // Kişinin istediği çıkış (SessionController.signOutEverywhere) önce sunucu + Bursa Hesabı oturumunu kapatır. Veli
  // bağlamış çocuk oturumunda sunucu 403 `cocuk.cikis_onayi_gerekli` der: yerel oturum silinmez, erişim yenilenir
  // (`cikisOnayiGerekli` artık true), çıkış PIN/veli onayı ekranından yapılır.
  sl<SessionController>().setRemoteSignOut(() async {
    final r = await sl<ProfileRepository>().logout();
    if (r case Failure(:final error) when ChildProfileCodes.isLogoutApprovalRequired(error)) {
      if (sl.isRegistered<ChildAccessController>()) unawaited(sl<ChildAccessController>().refresh());
      throw const ChildLogoutApprovalRequired();
    }
  });

  // Push yalnız canlıda ve Firebase ayarı verilmişse (bkz. PushConfig); başlatma main'de.
  final pushOptions = PushConfig.options;
  sl.registerLazySingleton<PushService>(() {
    if (!ApiConfig.isLive || pushOptions == null) return const DisabledPushService();
    final devices = LiveDeviceService(sl<DioClient>(instanceName: liveInstance));
    return FirebasePushService(
      options: pushOptions,
      session: sl(),
      register: ({required platform, required token, required appVersion, currentRefreshToken}) => devices.registerToken(
        platform: platform,
        token: token,
        appVersion: appVersion,
        currentRefreshToken: currentRefreshToken,
      ),
      unregister: devices.unregisterToken,
      markRead: (id) => sl<NotificationRepository>().read(id),
      onReceived: () {
        if (sl.isRegistered<UnreadNotifications>()) unawaited(sl<UnreadNotifications>().refresh());
      },
    );
  });
}

/// Ekranların bellekteki son verisi ([LoadableViewModel.clearMemo]) kişiye ve dile özeldir: girişte, çıkışta ve dil
/// değişince silinir; başka kişi ya da eski dilin içeriği bir an bile çizilmez. Süren GET'lere de yeni istek katılmaz
/// ([DioClient.forgetInFlight]).
void _clearScreenMemoOnChange(SessionController session, LocaleController locale) {
  String? owner() => session.isAuthenticated ? session.user?.id : null;
  void forget() {
    DioClient.forgetInFlight();
    LoadableViewModel.clearMemo();
  }

  var current = owner();
  session.addListener(() {
    final next = owner();
    if (next == current) return;
    current = next;
    forget();
  });
  locale.addListener(forget);
}
