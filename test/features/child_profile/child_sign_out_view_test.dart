import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/router/navigator_keys.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/child_access_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_sign_out.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/child_profile_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/view/child_sign_out_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo implements ChildProfileRepository {
  ApiResult<void> pin = const Success(null);
  ApiResult<ChildSignOutRequest>? request;
  final pins = <String>[];

  @override
  Future<ApiResult<ChildAccess>> access() async => const Success(ChildAccess.adult);
  @override
  Future<ApiResult<void>> signOutWithPin(String p) async {
    pins.add(p);
    return pin;
  }

  @override
  Future<ApiResult<ChildSignOutRequest>> requestSignOut() async => request!;
  @override
  Future<ApiResult<ChildSignOutRequest>> signOutRequestStatus(String id) async => request!;
  @override
  Future<ApiResult<void>> signOutWithCode(String id, String code) async => const Success(null);
}

final _t0 = DateTime.utc(2026, 12, 21, 10);

/// Çocuğun çıkış ekranı: PIN alanı (gizli, rakam klavyesi, otomatik doldurma yok), kalan deneme, kilit geri sayımı,
/// PIN tanımsızken yalnız "Velimden iste", bekleyen istek ve başarıda giriş ekranı.
void main() {
  late _Repo repo;
  late SessionController session;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    session = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'c1', firstName: 'Ece', lastName: 'K'));
    repo = _Repo();
  });

  Future<void> pump(WidgetTester tester, {bool pinSet = true}) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => ChildSignOutView(repository: repo, session: session, pinSet: pinSet, now: () => _t0),
        ),
        GoRoute(path: '/login', builder: (_, _) => const Scaffold(body: Text('giriş ekranı'))),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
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
      ),
    );
    await tester.pump();
  }

  TextField pinField(WidgetTester tester) =>
      tester.widget<TextField>(find.descendant(of: find.byKey(const Key('childSignOutPin')), matching: find.byType(TextField)));

  testWidgets('PIN alanı gizli, rakam klavyesi, öneri/otomatik doldurma yok; en çok 6 hane', (tester) async {
    await pump(tester);
    final f = pinField(tester);
    expect(f.obscureText, isTrue);
    expect(f.keyboardType, TextInputType.number);
    expect(f.enableSuggestions, isFalse);
    expect(f.autocorrect, isFalse);
    expect(f.autofillHints, isEmpty);
    await tester.enterText(find.byKey(const Key('childSignOutPin')), '12a34567');
    expect(f.controller!.text, '123456');
    expect(find.text('Velimden iste'), findsOneWidget);
  });

  testWidgets('yanlış PIN: kalan deneme gösterilir, alan temizlenir', (tester) async {
    repo.pin = const Failure(ValidationException(code: ChildProfileCodes.pinWrong, extras: {'kalanDeneme': 2}));
    await pump(tester);
    await tester.enterText(find.byKey(const Key('childSignOutPin')), '1111');
    await tester.tap(find.text('Çıkış yap'));
    await tester.pump();
    expect(find.text('PIN yanlış. 2 deneme hakkın kaldı.'), findsOneWidget);
    expect(pinField(tester).controller!.text, isEmpty);
    expect(session.isAuthenticated, isTrue);
  });

  testWidgets('yanlış PIN: kalan deneme gelmediyse yalnız "PIN yanlış."; 0 ise "Deneme hakkın kalmadı"; alan ipuçları', (tester) async {
    repo.pin = const Failure(ValidationException(code: ChildProfileCodes.pinWrong));
    await pump(tester);
    expect(find.text('Velinin belirlediği 4–6 haneli PIN.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('childSignOutPin')), '1111');
    await tester.tap(find.text('Çıkış yap'));
    await tester.pump();
    expect(find.text('PIN yanlış.'), findsOneWidget);

    repo.pin = const Failure(ValidationException(code: ChildProfileCodes.pinWrong, extras: {'kalanDeneme': 0}));
    await tester.enterText(find.byKey(const Key('childSignOutPin')), '2222');
    await tester.tap(find.text('Çıkış yap'));
    await tester.pump();
    expect(find.text('PIN yanlış. Deneme hakkın kalmadı.'), findsOneWidget);
  });

  testWidgets('kilit: alan kapalı, geri sayım (mm:ss)', (tester) async {
    repo.pin = Failure(
      ValidationException(
        code: ChildProfileCodes.pinLocked,
        extras: {'kilitBitis': _t0.add(const Duration(minutes: 15)).toIso8601String()},
      ),
    );
    await pump(tester);
    await tester.enterText(find.byKey(const Key('childSignOutPin')), '1111');
    await tester.tap(find.text('Çıkış yap'));
    await tester.pump();
    expect(find.textContaining('Kalan süre: 15:00.'), findsOneWidget);
    expect(pinField(tester).enabled, isFalse);
    await tester.tap(find.text('Çıkış yap'));
    await tester.pump();
    expect(repo.pins, hasLength(1), reason: 'kilitliyken düğme kapalı');
  });

  testWidgets('PIN tanımsız: PIN alanı yok, yalnız "Velimden iste"', (tester) async {
    await pump(tester, pinSet: false);
    expect(find.byKey(const Key('childSignOutPin')), findsNothing);
    expect(find.text('Velimden iste'), findsOneWidget);
    expect(find.text('PIN ile çık'), findsNothing);
  });

  testWidgets('Velimden iste → bekleme ekranı, kalan süre ve kod alanı', (tester) async {
    repo.request = Success(
      ChildSignOutRequest(id: 'i1', status: ChildSignOutRequestStatus.pending, expiresAt: _t0.add(const Duration(minutes: 10))),
    );
    await pump(tester);
    await tester.tap(find.text('Velimden iste'));
    await tester.pump();
    expect(find.text('Velinin onayı bekleniyor'), findsOneWidget);
    expect(find.text('İstek 10:00 daha geçerli.'), findsOneWidget);
    expect(find.byKey(const Key('childSignOutCode')), findsOneWidget);
    expect(find.text('PIN ile çık'), findsOneWidget);
    // Ekrandan çık: yoklama ve sayaç durur.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('doğru PIN: yerel oturum silinir, giriş ekranı', (tester) async {
    await pump(tester);
    await tester.enterText(find.byKey(const Key('childSignOutPin')), '2580');
    await tester.tap(find.text('Çıkış yap'));
    await tester.pumpAndSettle();
    expect(session.isGuest, isTrue);
    expect(find.text('giriş ekranı'), findsOneWidget);
  });
  // E2E bulgusu: `create` içinde `ChildAccessScope.of` Provider'ın debug assert'ine takılıyordu, ekran hiç açılmıyordu.
  // Ekran gerçek rotasından (parametresiz `ChildSignOutView`, DI + kapsam) açılır; PIN bilgisi kapsamdan okunur.
  testWidgets('gerçek rota: kapsamdaki erişimle açılır (create dinlemez); PIN yoksa yalnız "Velimden iste"', (tester) async {
    sl.allowReassignment = true;
    sl
      ..registerSingleton<SessionController>(session)
      ..registerSingleton<ChildProfileRepository>(repo);
    addTearDown(sl.reset);
    for (final pinSet in [true, false]) {
      final access = ChildAccessController(
        session: session,
        fetch: () async => Success(ChildAccess(isChild: true, permissions: const {}, pinSet: pinSet)),
      );
      await access.refresh();
      final router = GoRouter(navigatorKey: rootNavigatorKey, initialLocation: Routes.childSignOut, routes: childProfileRootRoutes);
      await tester.pumpWidget(
        ChildAccessScope(
          key: UniqueKey(),
          controller: access,
          child: MaterialApp.router(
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
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(ChildSignOutView), findsOneWidget);
      expect(find.byKey(const Key('childSignOutPin')), pinSet ? findsOneWidget : findsNothing, reason: 'pinSet=$pinSet');
      expect(find.text('Velimden iste'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      access.dispose();
    }
  });
}
