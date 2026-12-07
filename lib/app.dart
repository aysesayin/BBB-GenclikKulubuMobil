import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/di/locator.dart';
import 'core/network/api_endpoints.dart';
import 'core/network/live_features.dart';
import 'core/router/app_router.dart';
import 'core/router/routes.dart';
import 'core/services/connectivity_service.dart';
import 'core/session/session_controller.dart';
import 'core/storage/cache_store.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/locale_controller.dart';
import 'core/theme/theme_controller.dart';
import 'core/theme/ui_prefs_controller.dart';
import 'data/repositories/app_repository.dart';
import 'data/services/buan_tasks_service.dart';
import 'data/services/live/live_buan_tasks_service.dart';
import 'features/auth/bursa_hesap_return.dart';
import 'features/buan/tasks/steps/app_login_reporter.dart';
import 'features/onboarding/view_model/permissions_view_model.dart';
import 'l10n/l10n.dart';

class GenclikApp extends StatefulWidget {
  const GenclikApp({super.key});

  @override
  State<GenclikApp> createState() => _GenclikAppState();
}

class _GenclikAppState extends State<GenclikApp> {
  late final GoRouter _router = createRouter(sl<SessionController>());

  /// Canlı: Bursa Hesabı dönüşü giriş ekranı beklemiyorken gelirse (uzun süren kayıt, kapanıp dönüş bağlantısıyla
  /// yeniden açılan uygulama) girişi kendisi tamamlar.
  BursaHesapReturnHandler? _bursaHesapReturn;

  /// Canlı BU'AN: günde bir "uygulamaya giriş" bildirimi.
  BuanAppLoginReporter? _appLogin;

  @override
  void initState() {
    super.initState();
    if (ApiConfig.isLive) {
      _bursaHesapReturn = BursaHesapReturnHandler(
        browser: sl(),
        auth: sl(),
        session: sl(),
        ready: () => waitUntilOffSplash(_router),
        // Giriş / kayıt ekranıyla aynı yol: bu cihazda ilk girişse konum izni kartı, sonra Keşfet.
        onSignedIn: () => _router.go(
          PermissionsViewModel.routeAfterSignIn(shown: sl<SessionController>().permissionsShown, next: Routes.home),
        ),
      )..start();
      if (sl<BuanTasksService>() case final LiveBuanTasksService buan when LiveFeatures.on(LiveDomain.buan)) {
        _appLogin = BuanAppLoginReporter(session: sl(), cache: sl<CacheStore>(), send: buan.appLogin)..start();
      }
    }
  }

  @override
  void dispose() {
    unawaited(_bursaHesapReturn?.dispose());
    _appLogin?.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sl<SessionController>()),
          ChangeNotifierProvider<ThemeController>.value(value: sl<ThemeController>()),
          ChangeNotifierProvider<UiPrefsController>.value(value: sl<UiPrefsController>()),
          ChangeNotifierProvider<LocaleController>.value(value: sl<LocaleController>()),
          ValueListenableProvider<bool>.value(value: sl<ConnectivityService>().online),
          Provider<AppRepository>.value(value: sl<AppRepository>()),
        ],
        child: Selector2<ThemeController, LocaleController, (ThemeMode, Locale)>(
          selector: (_, t, l) => (t.mode, l.locale),
          builder: (context, prefs, _) => MaterialApp.router(
            onGenerateTitle: (ctx) => ctx.l10n.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: prefs.$1,
            routerConfig: _router,
            locale: prefs.$2,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              // Dinamik yazı boyutu desteklenir; kart düzenleri bozulmasın diye üst sınır 1.35.
              // Kolay Mod: +%20 yazı ve animasyonlar kapalı (MediaQuery.disableAnimations → context.reduceMotion).
              final mq = MediaQuery.of(context);
              final prefs = context.watch<UiPrefsController>();
              final base = mq.textScaler.clamp(maxScaleFactor: 1.35);
              final scaler = prefs.easyMode ? TextScaler.linear((base.scale(1) * prefs.textScale).clamp(1.2, 1.5)) : base;
              final page = child ?? const SizedBox.shrink();
              final oidc = _bursaHesapReturn;
              return MediaQuery(
                data: mq.copyWith(textScaler: scaler, disableAnimations: mq.disableAnimations || prefs.easyMode),
                child: oidc == null ? page : BursaHesapReturnOverlay(handler: oidc, child: page),
              );
            },
          ),
        ),
      );
}
