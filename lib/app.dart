import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/di/locator.dart';
import 'core/network/api_endpoints.dart';
import 'core/network/api_result.dart';
import 'core/network/live_features.dart';
import 'core/router/app_router.dart';
import 'core/router/navigator_keys.dart';
import 'core/router/routes.dart';
import 'core/router/top_location.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/crash_reporter.dart';
import 'core/services/live_crash_reporter.dart';
import 'core/session/child_access_controller.dart';
import 'core/session/session_controller.dart';
import 'core/storage/cache_store.dart';
import 'core/theme/app_icon_controller.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/brand_colors.dart';
import 'core/theme/locale_controller.dart';
import 'core/theme/theme_color_controller.dart';
import 'core/theme/theme_controller.dart';
import 'core/theme/ui_prefs_controller.dart';
import 'data/models/profile/child_access.dart';
import 'data/repositories/app_repository.dart';
import 'data/services/buan_tasks_service.dart';
import 'data/services/live/live_buan_tasks_service.dart';
import 'data/services/live/live_opportunity_service.dart';
import 'data/services/live/opportunity_favorite_migration.dart';
import 'data/services/opportunity_service.dart';
import 'features/buan/celebration/buan_celebration_presenter.dart';
import 'features/buan/points/buan_points_store.dart';
import 'features/buan/tasks/steps/app_login_reporter.dart';
import 'features/buan/tasks/steps/steps_reporter.dart';
import 'features/buan/tasks/steps/view_model/step_source.dart';
import 'features/child_profile/widgets/child_restriction_listener.dart';
import 'features/theme_strip/theme_strip_controller.dart';
import 'l10n/flutter_texts.dart';
import 'l10n/l10n.dart';

class GenclikApp extends StatefulWidget {
  const GenclikApp({super.key});

  @override
  State<GenclikApp> createState() => _GenclikAppState();
}

class _GenclikAppState extends State<GenclikApp> {
  /// Çocuk profili erişimi (menü, sekmeler, rota koruması); DI'sız testte yok (yetişkin).
  final ChildAccessController? _childAccess = sl.isRegistered<ChildAccessController>() ? sl<ChildAccessController>() : null;

  late final GoRouter _router = createRouter(sl<SessionController>(), childAccess: _childAccess);

  /// Oturum son bakışta açık mıydı (kapanma anını yakalamak için).
  bool _wasSignedIn = false;

  /// Canlı BU'AN: günde bir "uygulamaya giriş" bildirimi.
  BuanAppLoginReporter? _appLogin;

  /// Canlı BU'AN: açılışta ve öne gelişte günün adım toplamı (adım ekranı açılmasa da).
  BuanStepsReporter? _steps;

  /// Canlı BU'AN: kazanım kutlaması (web ile ortak "görüldü" damgası).
  BuanCelebrationPresenter? _celebrations;

  /// Canlı fırsatlar: eski sürümün cihazdaki favorilerini girişte bir kez hesaba taşır.
  OpportunityFavoriteMigration? _favoriteMigration;

  /// Ekrandaki (en üstteki) sayfanın yolu: ödeme, satın al ve görev ekranları `push` ile açılır, onlar da sayılır.
  String get _path => topLocation(_router.routerDelegate.currentConfiguration).path;

  void _onRoute() => _celebrations?.onRoute(_path);

  /// Sunucu çocuk oturumunu kapattı (veli cihazı kaldırdı, 18 yaş): giriş ekranı nedeniyle açılır.
  void _onSession() {
    final session = sl<SessionController>();
    final closed = _wasSignedIn && session.isGuest;
    _wasSignedIn = session.isAuthenticated;
    if (closed && session.signOutReason != null) _router.go(Routes.login);
  }

  @override
  void initState() {
    super.initState();
    // Hata bildirimine açık sayfanın yolu eklenir.
    if (sl<CrashReporter>() case final LiveCrashReporter reporter) reporter.page = () => _path;
    _childAccess?.start();
    _wasSignedIn = sl<SessionController>().isAuthenticated;
    sl<SessionController>().addListener(_onSession);
    // Tema rengi: son bilinen site renkleriyle açılır, panelde değiştiyse burada yenilenir (canlıda).
    unawaited(sl<ThemeColorController>().refreshSite());
    // Uygulama ikonu: panelin seçimi okunur, geçerli ikon telefona bildirilir (Android'de çıkınca değişir).
    unawaited(sl<AppIconController>().refreshSite());
    // Kutlama şeridi: öne gelişte ve tema bitince kendisi yeniden okur.
    sl<ThemeStripController>().start();
    // BU'AN puanı her sayfada aynı: görev sonrası, yolda puan varken ve öne gelişte kendiliğinden tazelenir.
    BuanPointsStore.shared?.startAutoSync();
    if (ApiConfig.isLive) {
      if (sl<OpportunityService>() case final LiveOpportunityService opportunities) {
        _favoriteMigration = OpportunityFavoriteMigration(session: sl(), cache: sl<CacheStore>(), service: opportunities)..start();
      }
      if (sl<BuanTasksService>() case final LiveBuanTasksService buan when LiveFeatures.on(LiveDomain.buan)) {
        // Çocuk oturumunda BUAN izni kapalıyken arka plan BU'AN istekleri (kutlama, uygulama girişi, adım) gitmez;
        // izin açılınca (erişim değişince) yeniden denenir.
        final access = _childAccess;
        bool buanAllowed() => access?.allows(ChildPermission.buan) ?? true;
        final celebrations = _celebrations = BuanCelebrationPresenter(
          session: sl(),
          allowed: buanAllowed,
          allowedChanges: access,
          fetch: buan.celebrations,
          markSeen: buan.markCelebrationsSeen,
          context: () => _router.routerDelegate.navigatorKey.currentContext,
          location: () => _path,
        );
        // Olay uçlarının yanıtından sonra kutlama sorulur (yeni kazanım olabilir).
        Future<ApiResult<T>> thenCelebrate<T>(Future<ApiResult<T>> call) async {
          final r = await call;
          if (r is Success) celebrations.check(force: true);
          return r;
        }

        _appLogin = BuanAppLoginReporter(
          session: sl(),
          cache: sl<CacheStore>(),
          send: () => thenCelebrate(buan.appLogin()),
          allowed: buanAllowed,
          allowedChanges: access,
        )..start();
        // Telefon sayarı adım ekranıyla aynı kayıtta: açılışta okunan değer ekranda da sayılır.
        final health = HealthStepSensor(tracker: StepTracker.cache(sl<CacheStore>()));
        _steps = BuanStepsReporter(
          session: sl(),
          cache: sl<CacheStore>(),
          today: health.todayTotalSilently,
          yesterday: health.yesterdayTotal,
          send: ({required date, required steps}) => thenCelebrate(buan.reportSteps(date: date, steps: steps)),
          allowed: buanAllowed,
          allowedChanges: access,
        )..start();
        _router.routerDelegate.addListener(_onRoute);
        // İlk kare çizilip yönlendirme oturunca (açılış ekranı geçince) sorulur.
        WidgetsBinding.instance.addPostFrameCallback((_) => celebrations.start());
      }
    }
  }

  @override
  void dispose() {
    sl<SessionController>().removeListener(_onSession);
    _appLogin?.dispose();
    _favoriteMigration?.dispose();
    _steps?.dispose();
    _celebrations?.dispose();
    _router.routerDelegate.removeListener(_onRoute);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sl<SessionController>()),
          ChangeNotifierProvider<ThemeController>.value(value: sl<ThemeController>()),
          ChangeNotifierProvider<ThemeColorController>.value(value: sl<ThemeColorController>()),
          ChangeNotifierProvider<AppIconController>.value(value: sl<AppIconController>()),
          ChangeNotifierProvider<UiPrefsController>.value(value: sl<UiPrefsController>()),
          ChangeNotifierProvider<LocaleController>.value(value: sl<LocaleController>()),
          ValueListenableProvider<bool>.value(value: sl<ConnectivityService>().online),
          Provider<AppRepository>.value(value: sl<AppRepository>()),
        ],
        child: Selector3<ThemeController, LocaleController, ThemeColorController, (ThemeMode, Locale, BrandColors)>(
          selector: (_, t, l, c) => (t.mode, l.locale, c.colors),
          builder: (context, prefs, _) => _withChildAccess(MaterialApp.router(
            onGenerateTitle: (ctx) => ctx.l10n.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightFor(prefs.$3),
            darkTheme: AppTheme.darkFor(prefs.$3),
            themeMode: prefs.$1,
            routerConfig: _router,
            locale: prefs.$2,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...flutterTextDelegates,
            ],
            builder: (context, child) {
              // Durum çubuğu simgeleri temaya uyar. Koyu başlıklı sayfa (pazar, hikâye, çark) kendi değerini verir;
              // varsayılan olmazsa o sayfadan çıkınca simgeler beyaz kalır.
              final scoped = StatusBarDefault(child: AppMediaScope(child: child ?? const SizedBox.shrink()));
              final access = _childAccess;
              // Çocuk oturumunda GET dışı işlem 403 `cocuk.*` aldıysa "Velinin işi" kutusu (site CocukKisitDiyalogu).
              return access == null
                  ? scoped
                  : ChildRestrictionListener(controller: access, navigatorKey: rootNavigatorKey, child: scoped);
            },
          )),
        ),
      );

  Widget _withChildAccess(Widget app) {
    final controller = _childAccess;
    return controller == null ? app : ChildAccessScope(controller: controller, child: app);
  }
}

/// Kendi değerini vermeyen sayfalar için durum çubuğu simgelerinin rengi: açık temada koyu, koyu temada açık.
class StatusBarDefault extends StatelessWidget {
  const StatusBarDefault({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    child: child,
  );
}
