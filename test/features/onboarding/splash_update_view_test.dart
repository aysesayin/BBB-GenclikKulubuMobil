import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/app/app_config.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/app_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/splash/view/splash_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'fakes.dart';

/// Zorunlu güncelleme ekranı: kurulu 1.0.0 (PackageInfo taklidi) < en düşük sürüm → başlık + mesaj (+ "Güncelle"),
/// karşılamaya geçilmez; iki tasarım boyutunda taşma yok. (Butona basılmaz: test makinesinde mağaza açılmasın.)
void main() {
  final sl = GetIt.instance;

  setUpAll(() {
    registerAuthFallbacks();
    PackageInfo.setMockInitialValues(appName: 'x', packageName: 'x', version: '1.0.0', buildNumber: '7', buildSignature: '');
  });

  tearDown(sl.reset);

  Future<AppLocalizations> pump(WidgetTester tester, AppConfig config, Size size, {double textScale = 1}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = stubApp(config);
    when(app.fetchConfig).thenAnswer((_) async => Success(config));
    sl
      ..registerSingleton<SessionController>(stubSession(onboardingSeen: true))
      ..registerSingleton<AppRepository>(app);
    final router = GoRouter(
      initialLocation: Routes.splash,
      routes: [
        GoRoute(path: Routes.splash, builder: (_, _) => const SplashView()),
        GoRoute(path: Routes.welcome, builder: (_, _) => const Text('WELCOME')),
      ],
    );
    await tester.pumpWidget(
      withPrefs(
        await testPrefs(),
        MaterialApp.router(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    return lookupAppLocalizations(const Locale('tr'));
  }

  for (final size in const [Size(393, 852), Size(360, 800)]) {
    testWidgets('mağaza adresi varsa "Güncelle" butonu; karşılamaya geçilmez @ ${size.width.toInt()}', (tester) async {
      const config = AppConfig(minVersion: '1.0.1', storeUrl: 'https://play.google.com/store/apps/details?id=x');
      final l = await pump(tester, config, size);
      expect(tester.takeException(), isNull);
      expect(find.text(l.onbUpdateTitle), findsOneWidget);
      expect(find.text(l.onbUpdateMessage), findsOneWidget);
      expect(find.text(l.onbUpdateCta), findsOneWidget);
      expect(find.text('WELCOME'), findsNothing);
    });
  }

  testWidgets('küçük ekran + büyük yazı: taşmaz, "Güncelle" kaydırılarak erişilir', (tester) async {
    const config = AppConfig(minVersion: '1.0.1', storeUrl: 'https://play.google.com/store/apps/details?id=x');
    final l = await pump(tester, config, const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text(l.onbUpdateCta));
    expect(tester.getRect(find.text(l.onbUpdateCta)).bottom, lessThanOrEqualTo(568));
  });

  testWidgets('mağaza adresi yoksa yalnız mesaj (buton yok)', (tester) async {
    final l = await pump(tester, const AppConfig(minVersion: '2.0.0'), const Size(360, 800));
    expect(tester.takeException(), isNull);
    expect(find.text(l.onbUpdateMessage), findsOneWidget);
    expect(find.text(l.onbUpdateCta), findsNothing);
    expect(find.text('WELCOME'), findsNothing);
  });

  testWidgets('kurulu sürüm en düşük sürüme eşitse karşılamaya geçer', (tester) async {
    final l = await pump(tester, const AppConfig(minVersion: '1.0.0', storeUrl: 'https://play.google.com/x'), const Size(393, 852));
    expect(find.text('WELCOME'), findsOneWidget);
    expect(find.text(l.onbUpdateTitle), findsNothing);
  });
}
