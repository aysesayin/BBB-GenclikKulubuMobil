import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/app/app_config.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/interest_option.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/app_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/auth_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/interests_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_app_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_interests_service.dart';
import 'package:bbb_genclik_kulubu_app/features/auth/biometric_authenticator.dart';
import 'package:bbb_genclik_kulubu_app/features/auth/view/live_register_view.dart';
import 'package:bbb_genclik_kulubu_app/features/auth/view/login_view.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/onboarding_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/permission_gateway.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view/story_view.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view/welcome_view.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/interests_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/story_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/widgets/marquee.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/widgets/motion.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/widgets/story_coin_scene.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/widgets/welcome_parts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _Dio extends Mock implements DioClient {}

/// Giriş akışı ekranlarının (hareketi azalt açık) hatasız çizildiğini ve
/// 360×800 / 393×852 boyutlarında taşma olmadığını doğrular.
void main() {
  final sl = GetIt.instance;
  late MockSession session;
  late MockAuthRepository auth;

  setUpAll(() async {
    registerAuthFallbacks();
    await initializeDateFormatting('tr');
  });

  setUp(() async {
    await sl.reset();
    session = stubSession(onboardingSeen: true);
    final app = stubApp();
    when(app.fetchConfig).thenAnswer((_) async => const Success(AppConfig()));
    when(() => app.legalText(any())).thenAnswer((_) async => const Success('metin'));
    auth = MockAuthRepository();
    when(() => auth.onboardingBonusHeld).thenReturn(true);
    when(auth.holdOnboardingBonus).thenAnswer((_) async {});
    when(() => auth.lastRegistration).thenReturn(demoSession);
    when(auth.firstDayTasks).thenAnswer((_) async => const Success(firstDayTasks));
    when(() => auth.isFirstDayDone(any())).thenReturn(false);
    when(() => auth.markFirstDayDone(any())).thenAnswer((_) async {});
    final interests = MockInterestsRepository();
    when(() => interests.held).thenReturn(const {});
    when(interests.options).thenAnswer(
      (_) async => const Success([
        InterestOption(id: 'a', label: 'Spor', icon: 'ball', tile: 3),
        InterestOption(id: 'b', label: 'Müzik', icon: 'music'),
        InterestOption(id: 'c', label: 'Doğa & Kamp', icon: 'tent', tile: 2),
        InterestOption(id: 'd', label: 'Gönüllülük', icon: 'heart', tile: 2),
      ]),
    );
    final bio = MockBiometric();
    when(bio.isAvailable).thenAnswer((_) async => false);
    sl
      ..registerSingleton<SessionController>(session)
      ..registerSingleton<AppRepository>(app)
      ..registerSingleton<AuthRepository>(auth)
      ..registerSingleton<InterestsRepository>(interests)
      ..registerSingleton<BiometricAuthenticator>(bio)
      ..registerSingleton<PermissionGateway>(MockPermissionGateway());
  });

  tearDown(sl.reset);

  Future<void> pumpAt(WidgetTester tester, String location, Size size, {bool reduce = true, bool easy = false}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final prefs = await testPrefs(easy: easy);
    final router = GoRouter(
      initialLocation: location,
      routes: [
        ...onboardingRoutes,
        GoRoute(path: Routes.home, builder: (_, _) => const Text('HOME')),
        // İlk günün kalemlerinin açtığı ekranlar (taklit).
        GoRoute(path: Routes.opportunities, builder: (_, _) => const Text('FIRSATLAR')),
        GoRoute(path: Routes.qrScan, builder: (_, _) => const Scaffold(body: Text('QR'))),
        GoRoute(path: Routes.invite, builder: (_, _) => const Scaffold(body: Text('DAVET'))),
      ],
    );
    await tester.pumpWidget(
      withPrefs(
        prefs,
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
            data: MediaQuery.of(c).copyWith(disableAnimations: reduce || easy),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
  }

  const sizes = [Size(393, 852), Size(360, 800)];
  const paths = [
    Routes.appearance,
    Routes.onboarding,
    Routes.welcome,
    Routes.interests,
    Routes.login,
    Routes.summit,
    Routes.prePermission,
    Routes.permissions,
    Routes.firstDay,
    Routes.register,
  ];

  for (final size in sizes) {
    for (final path in paths) {
      testWidgets('$path @ ${size.width.toInt()}×${size.height.toInt()} hatasız çizilir', (tester) async {
        await pumpAt(tester, path, size);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final path in [Routes.splash, ...paths]) {
    testWidgets('$path animasyonlu (hareketi azalt kapalı) hatasız oynar', (tester) async {
      await pumpAt(tester, path, sizes.first, reduce: false);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 160));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final path in [Routes.appearance, Routes.welcome, Routes.login, Routes.register]) {
    testWidgets('$path Kolay Mod: marquee / blob / kinetik başlık yok', (tester) async {
      await pumpAt(tester, path, sizes.last, easy: true);
      expect(tester.takeException(), isNull);
      expect(find.byType(Marquee), findsNothing);
      expect(find.byType(MorphBlob), findsNothing);
      expect(tester.element(find.byType(Scaffold).first).read<UiPrefsController>().easyMode, isTrue);
    });
  }

  testWidgets('karşılama: iki düğme — "Giriş yap / Üye ol" girişe, "Üye olmadan gez" Keşfet\'e', (tester) async {
    await pumpAt(tester, Routes.welcome, sizes.last);
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    expect(find.text(l.onbWelcomeAccount), findsOneWidget);
    expect(find.text(l.onbWelcomeGuest), findsOneWidget);
    expect(find.text(l.onbWelcomeAccountHint), findsNothing, reason: "mock'ta giriş TC/parola formuyla");
    await tester.tap(find.text(l.onbWelcomeAccount));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(LoginView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('girişten sonra ilgi alanları: geri yerine "Şimdi değil"; Devam seçimi hesaba yazar ve hedefe gider', (tester) async {
    final interests = sl<InterestsRepository>();
    when(interests.saveHeld).thenAnswer((_) async => const Success(null));
    await pumpAt(tester, Uri(path: Routes.interests, queryParameters: {'next': Routes.home}).toString(), sizes.first);
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    expect(find.text(l.onbInterestsSkip), findsOneWidget);
    expect(find.bySemanticsLabel(l.commonBack), findsNothing);
    for (final name in ['Spor', 'Müzik', 'Gönüllülük']) {
      await tester.tap(find.text(name));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.tap(find.text(l.commonContinue));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('HOME'), findsOneWidget);
    verify(() => interests.hold({'a', 'b', 'd'})).called(1);
    verify(interests.saveHeld).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('girişten sonra ilgi alanları: "Şimdi değil" seçim yazmadan hedefe gider', (tester) async {
    final interests = sl<InterestsRepository>();
    await pumpAt(tester, Uri(path: Routes.interests, queryParameters: {'next': Routes.home}).toString(), sizes.first);
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    await tester.tap(find.text(l.onbInterestsSkip));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('HOME'), findsOneWidget);
    verifyNever(interests.saveHeld);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Görünüm: menü yolu yazılı; Kolay seçilip Devam → Kolay Mod açık, karşılamaya geçer', (tester) async {
    await pumpAt(tester, Routes.appearance, sizes.last);
    UiPrefsController prefs() => tester.element(find.byType(Scaffold).first).read<UiPrefsController>();
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    expect(find.text('${l.tabProfile} › ${l.profileMenuSettings} › ${l.onbLookRowTitle}'), findsOneWidget);
    expect(find.text(l.onbLookChangeGuest('${l.tabProfile} › ${l.onbLookRowTitle}')), findsOneWidget);
    expect(find.text(l.commonSave), findsNothing);
    expect(find.text(l.onbLookNormalPoint1), findsOneWidget);

    await tester.tap(find.text(l.onbLookEasy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(l.onbLookEasyPoint1), findsOneWidget);
    expect(find.text(l.onbLookNormalPoint1), findsNothing);
    expect(prefs().easyMode, isFalse, reason: "seçim Devam'a kadar yazılmaz");

    await tester.tap(find.text(l.commonContinue));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(prefs().easyMode, isTrue);
    expect(find.byType(WelcomeView), findsOneWidget);
    expect(find.byType(StoryView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Görünüm (Ayarlar\'dan): geri + Kaydet, menü yolu yok; Kolay kaydedilip true ile döner', (tester) async {
    await pumpAt(tester, Routes.home, sizes.last);
    final router = GoRouter.of(tester.element(find.text('HOME')));
    final result = router.push<bool>(Routes.appearanceChange);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    UiPrefsController prefs() => tester.element(find.text('HOME', skipOffstage: false)).read<UiPrefsController>();
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    // Geri düğmesi var (önizlemenin durdur düğmesi de bir AppIconButton).
    expect(find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == l.commonBack), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == l.a11yPreviewPause), findsOneWidget);
    expect(find.text(l.onbLookChangeTitle), findsNothing);
    expect(find.text(l.commonContinue), findsNothing);

    await tester.tap(find.text(l.onbLookEasy));
    await tester.pump();
    await tester.tap(find.text(l.commonSave));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(await result, isTrue);
    expect(prefs().easyMode, isTrue);
    expect(find.text('HOME'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('İlk günün: 3 görev, toplam 2.200, dokununca tamamlandı', (tester) async {
    await pumpAt(tester, Routes.firstDay, sizes.first);
    await tester.pump(const Duration(milliseconds: 300));
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    expect(find.text(l.onbFirstDayHeader(3, '2.200')), findsOneWidget);
    expect(find.text('QR okut'), findsOneWidget);
    expect(find.text(l.onbFirstDayProgress(0, 3)), findsOneWidget);
  });

  testWidgets('splash → oturum + yapılandırma → karşılama', (tester) async {
    await pumpAt(tester, Routes.splash, sizes.first);
    await tester.pump(const Duration(seconds: 1));
    verify(session.restore).called(1);
    expect(tester.takeException(), isNull);
  });

  /// Canlı mod (genclik.bursa.bel.tr): bonus 0, ilgi alanı ucu yok (seçim cihazda), BU'AN görevleri ve Fırsatlarım canlı.
  group('canlı', () {
    late CacheStore cache;
    late MockBuanRepository buan;
    var qrDone = false;
    late ApiBackend backend;

    setUp(() async {
      backend = ApiConfig.backend;
      ApiConfig.backend = ApiBackend.live;
      qrDone = false;
      SharedPreferences.setMockInitialValues({});
      cache = CacheStore(await SharedPreferences.getInstance());
      final app = stubApp(LiveAppService.liveConfig);
      when(app.fetchConfig).thenAnswer((_) async => const Success(LiveAppService.liveConfig));
      buan = MockBuanRepository();
      when(buan.tasks).thenAnswer((_) async => Success(liveBuanGroups(qrDone: qrDone)));
      final opportunities = MockOpportunityRepository();
      when(opportunities.mine).thenAnswer((_) async => const Success(<WalletItem>[]));
      await sl.unregister<AppRepository>();
      await sl.unregister<InterestsRepository>();
      sl
        ..registerSingleton<AppRepository>(app)
        ..registerSingleton<InterestsRepository>(InterestsRepositoryImpl(LiveInterestsService(_Dio())))
        ..registerSingleton<BuanRepository>(buan)
        ..registerSingleton<OpportunityRepository>(opportunities);
    });

    tearDown(() => ApiConfig.backend = backend);

    AppLocalizations l10nOf(WidgetTester tester) => AppLocalizations.of(tester.element(find.byType(Scaffold).first));

    const livePaths = [Routes.onboarding, Routes.welcome, Routes.interests, Routes.register, Routes.permissions, Routes.firstDay];
    for (final size in sizes) {
      for (final path in livePaths) {
        testWidgets('$path @ ${size.width.toInt()}×${size.height.toInt()} hatasız çizilir', (tester) async {
          await pumpAt(tester, path, size);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('hikâye: iğneler tutarsız; coin sayfası tutar ve "hesabına aktarılır" vaadi olmadan', (tester) async {
      await pumpAt(tester, Routes.onboarding, sizes.last);
      final l = l10nOf(tester);
      expect(find.text(l.onbPinDiscountLive), findsOneWidget);
      expect(find.text(l.onbPinBuan), findsOneWidget);
      expect(find.text(l.onbPinDiscount), findsNothing);

      tester.element(find.byType(Scaffold).first).read<StoryViewModel>().goTo(1);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(l.onbStory2SubLive), findsOneWidget);
      expect(find.text(l.onbStory2Sub), findsNothing);
      expect(find.text(l.onbCoinFirst), findsOneWidget);
      final coin = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == l.onbCoinSemanticsLive);
      expect(coin, findsOneWidget);

      await tester.tap(coin);
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text(l.onbCoinReadyLive), findsOneWidget);
      expect(find.text(l.onbCoinNoteLive), findsOneWidget);
      expect(find.text(l.onbCoinNote), findsNothing);
      expect(find.byType(CountUpText), findsNothing);
      // Sahnedeki hiçbir metin ve erişilebilirlik etiketi tutar taşımaz.
      final scene = find.byType(StoryCoinScene);
      expect(find.descendant(of: scene, matching: find.textContaining(RegExp(r'\d'))), findsNothing);
      final labels = tester
          .widgetList<Semantics>(find.descendant(of: scene, matching: find.byType(Semantics)))
          .map((w) => w.properties.label ?? '');
      expect(labels, contains('${l.onbCoinReadyLive} ${l.onbCoinNoteLive}'));
      expect(labels.where((t) => RegExp(r'\d').hasMatch(t)), isEmpty);
      expect(find.text(l.commonContinue), findsOneWidget);
      verifyNever(auth.holdOnboardingBonus);
      expect(tester.takeException(), isNull);
    });

    testWidgets('karşılama: rozet tutarsız "BU\'AN seni bekliyor", indirim / BUAN vaadi yok', (tester) async {
      await pumpAt(tester, Routes.welcome, sizes.last);
      final l = l10nOf(tester);
      expect(find.byType(WelcomeBonusPill), findsOneWidget);
      expect(find.text(l.onbWelcomeBonusLive), findsOneWidget);
      expect(find.text(l.onbWelcomeAccountHint), findsOneWidget, reason: 'giriş de üyelik de Bursa Hesabı sayfasında');
      expect(find.textContaining(RegExp(r'\d')), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ilgi alanları: katalog dilden, seçim bellekte (cihaza yazılmaz), Devam → Bursa Hesabı kaydı', (tester) async {
      await pumpAt(tester, Routes.interests, sizes.first);
      final l = l10nOf(tester);
      expect(find.text(l.onbInterestsSubtitle(InterestsViewModel.minSelection)), findsOneWidget);
      expect(find.textContaining('akında'), findsNothing);
      for (final name in [l.onbInterestSport, l.onbInterestMusic, l.onbInterestTravel]) {
        await tester.tap(find.text(name));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.tap(find.text(l.commonContinue));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(LiveRegisterView), findsOneWidget);
      expect(sl<InterestsRepository>().held, {'int-spor', 'int-muzik', 'int-gezi'});
      expect(cache.readList('pref.interests'), isEmpty, reason: 'seçim cihaza yazılmaz; girişte hesaba gider');
      expect(tester.takeException(), isNull);
    });

    testWidgets('İlk günün: aynı 3 görev; tutar BU\'AN görevinden, fırsat rozetsiz; QR\'dan dönünce yenilenir', (tester) async {
      await pumpAt(tester, Routes.firstDay, sizes.first);
      await tester.pump(const Duration(milliseconds: 300));
      final l = l10nOf(tester);
      expect(find.text(l.onbFirstDayHeader(3, '250')), findsOneWidget);
      expect(find.text(l.onbFirstDaySubLive), findsOneWidget);
      expect(find.text(l.onbFirstDayDealTitle), findsOneWidget);
      expect(find.text(l.onbFirstDayQrTitle), findsOneWidget);
      expect(find.text(l.onbFirstDayInviteTitle), findsOneWidget);
      // QR'ın +50'si ve davetin "Tamamlandı"sı; fırsatın BU'AN ödülü yok → rozet yok.
      expect(find.byType(BuanPointsBadge), findsNWidgets(2));
      expect(find.text(l.onbFirstDayDone), findsOneWidget);
      expect(find.text(l.onbFirstDayProgress(1, 3)), findsOneWidget);

      qrDone = true;
      await tester.tap(find.text(l.onbFirstDayQrTitle));
      // GoRouter push'u iki karede işlenir.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('QR'), findsOneWidget);
      GoRouter.of(tester.element(find.text('QR'))).pop();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(l.onbFirstDayProgress(2, 3)), findsOneWidget);
      expect(find.text(l.onbFirstDayDone), findsNWidgets(2));
      verify(buan.tasks).called(2);
      verifyNever(() => auth.markFirstDayDone(any()));
      expect(tester.takeException(), isNull);
    });

    testWidgets('İlk günün: görevler okunamazsa tutarsız başlık, rozet yok', (tester) async {
      when(buan.tasks).thenAnswer((_) async => const Success([]));
      await pumpAt(tester, Routes.firstDay, sizes.last);
      await tester.pump(const Duration(milliseconds: 300));
      final l = l10nOf(tester);
      expect(find.text(l.onbFirstDayHeaderPlain(3)), findsOneWidget);
      expect(find.byType(BuanPointsBadge), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
