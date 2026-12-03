import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/services/oidc_browser_flow.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/auth_session.dart';
import 'package:bbb_genclik_kulubu_app/features/auth/bursa_hesap_return.dart';
import 'package:bbb_genclik_kulubu_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../onboarding/fakes.dart';

class _Browser implements OidcBrowserFlow {
  final returns = StreamController<OidcReturn>();
  bool started = false;

  @override
  void start() => started = true;

  @override
  Stream<OidcReturn> get lateReturns => returns.stream;

  @override
  Future<OidcReturn> authorize(Uri authorizeUrl, {Duration timeout = const Duration(minutes: 5)}) =>
      throw UnimplementedError();

  @override
  Future<void> openLogout(Uri logoutUrl) async {}
}

/// Kayıt / giriş, giriş ekranı artık beklemiyorken bitti: oturum kendiliğinden açılmalı.
void main() {
  setUpAll(() {
    registerAuthFallbacks();
    registerFallbackValue(const OidcReturn(code: '', state: ''));
  });

  const ret = OidcReturn(code: 'k1', state: 's1');
  late _Browser browser;
  late MockAuthRepository auth;
  late MockSession session;
  late int signedIn;
  late Completer<void> splash;

  BursaHesapReturnHandler handler() => BursaHesapReturnHandler(
    browser: browser,
    auth: auth,
    session: session,
    ready: () => splash.future,
    onSignedIn: () => signedIn++,
  )..start();

  setUp(() {
    browser = _Browser();
    auth = MockAuthRepository();
    session = MockSession();
    signedIn = 0;
    splash = Completer<void>()..complete();
    when(() => session.isAuthenticated).thenReturn(false);
    when(
      () => session.signIn(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
        user: any(named: 'user'),
      ),
    ).thenAnswer((_) async {});
    when(() => session.markOnboardingSeen()).thenAnswer((_) async {});
  });

  test('geç dönüş: oturum açılır ve kişi içeri alınır', () async {
    when(() => auth.completeBursaHesapReturn(any())).thenAnswer((_) async => const Success(demoSession));
    final h = handler();
    final busy = <bool>[];
    h.busy.addListener(() => busy.add(h.busy.value));
    expect(browser.started, isTrue);

    browser.returns.add(ret);
    await pumpEventQueue();

    final sent = verify(() => auth.completeBursaHesapReturn(captureAny())).captured.single as OidcReturn;
    expect((sent.code, sent.state), ('k1', 's1'));
    verify(() => session.signIn(accessToken: 'a', refreshToken: 'r', user: any(named: 'user'))).called(1);
    verify(() => session.markOnboardingSeen()).called(1);
    expect(signedIn, 1);
    expect(busy, [true, false]);
  });

  test('açılış ekranı işini bitirmeden dönüş işlenmez (oturum geri yüklemesiyle yarışmaz)', () async {
    splash = Completer<void>();
    when(() => auth.completeBursaHesapReturn(any())).thenAnswer((_) async => const Success(demoSession));
    handler();
    browser.returns.add(ret);
    await pumpEventQueue();
    verifyNever(() => auth.completeBursaHesapReturn(any()));

    splash.complete();
    await pumpEventQueue();
    verify(() => auth.completeBursaHesapReturn(any())).called(1);
    expect(signedIn, 1);
  });

  test('zaten oturum açıksa dönüş yok sayılır', () async {
    when(() => session.isAuthenticated).thenReturn(true);
    handler();
    browser.returns.add(ret);
    await pumpEventQueue();
    verifyNever(() => auth.completeBursaHesapReturn(any()));
    expect(signedIn, 0);
  });

  test('oturum cihaza yazılamazsa hata yayınlanır, uygulama çökmez, kilit kalkar', () async {
    when(() => auth.completeBursaHesapReturn(any())).thenAnswer((_) async => const Success(demoSession));
    when(
      () => session.signIn(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
        user: any(named: 'user'),
      ),
    ).thenThrow(StateError('depo yazılamadı'));
    final h = handler();
    browser.returns.add(ret);
    await pumpEventQueue();
    expect(h.failure.value, isA<StateError>());
    expect(h.busy.value, isFalse);
    expect(signedIn, 0);
  });

  test('tamamlanamazsa hata yayınlanır, yönlendirme yapılmaz, kilit kalkar', () async {
    when(() => auth.completeBursaHesapReturn(any())).thenAnswer((_) async => const Failure(NetworkException()));
    final h = handler();
    browser.returns.add(ret);
    await pumpEventQueue();
    expect(h.failure.value, isA<NetworkException>());
    expect(h.busy.value, isFalse);
    expect(signedIn, 0);
    verifyNever(
      () => session.signIn(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
        user: any(named: 'user'),
      ),
    );
  });

  testWidgets('açılış ekranı beklemesi: ilk çizimden önce ve /splash\'tayken sürer, hedefe gidilince biter', (tester) async {
    final router = GoRouter(
      initialLocation: Routes.splash,
      routes: [
        GoRoute(path: Routes.splash, builder: (_, _) => const SizedBox()),
        GoRoute(path: Routes.welcome, builder: (_, _) => const SizedBox()),
      ],
    );
    addTearDown(router.dispose);
    var settled = false;
    unawaited(waitUntilOffSplash(router).then((_) => settled = true));

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    expect(settled, isFalse);

    router.go(Routes.welcome);
    await tester.pumpAndSettle();
    expect(settled, isTrue);
  });

  testWidgets('kabuk: tamamlanırken "Giriş yapılıyor…" ekranı kilitler, hata kısa uyarıyla gösterilir', (tester) async {
    // Akış ve bekleyiciler test gövdesinde (sahte zaman) kurulur; setUp'takiler pump ile ilerlemez.
    browser = _Browser();
    splash = Completer<void>()..complete();
    final done = Completer<ApiResult<AuthSession>>();
    when(() => auth.completeBursaHesapReturn(any())).thenAnswer((_) => done.future);
    final h = handler();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => BursaHesapReturnOverlay(handler: h, child: child!),
        home: const Scaffold(body: Text('Karşılama')),
      ),
    );

    // Sayfa geçiş bariyerleri renksizdir; renkli ve kapatılamaz olan yalnız "Giriş yapılıyor" katmanı.
    final lock = find.byWidgetPredicate((w) => w is ModalBarrier && w.color != null && !w.dismissible);
    expect(lock, findsNothing);

    browser.returns.add(ret);
    await tester.pump(); // dönüş işlenir, kilit açılır
    await tester.pump(); // katman çizilir
    expect(find.text('Giriş yapılıyor…'), findsOneWidget);
    expect(lock, findsOneWidget);

    done.complete(const Failure(NetworkException()));
    await tester.pump();
    await tester.pump();
    expect(find.text('Giriş yapılıyor…'), findsNothing);
    expect(lock, findsNothing);
    final l = await AppLocalizations.delegate.load(const Locale('tr'));
    expect(find.text(l.offlineTitle), findsOneWidget);
    expect(h.failure.value, isNull);
  });
}
