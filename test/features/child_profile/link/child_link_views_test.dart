import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/link/view/child_device_link_view.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/link/view/child_setup_view.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/link/view_model/child_device_link_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'child_link_fakes.dart';

void main() {
  late FakeChildLinkRepository repo;
  late SessionController session;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    session = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
    await session.restore();
    repo = FakeChildLinkRepository();
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => screen),
        GoRoute(path: '/kesfet', builder: (_, _) => const Scaffold(body: Text('keşfet'))),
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

  group('Çocuk profili kur (elle kod)', () {
    Widget screen() => ChildSetupView(repository: repo, session: session, onLinked: (c) => GoRouter.of(c).go('/kesfet'));

    testWidgets('kod alanı yalnız 6 rakam alır; bağlanınca Keşfet', (tester) async {
      await pump(tester, screen());
      expect(find.text('QR okut'), findsOneWidget);
      final field = find.byKey(const Key('childSetupCode'));
      await tester.enterText(field, '48a29131');
      final text = tester.widget<TextField>(find.descendant(of: field, matching: find.byType(TextField)));
      expect(text.controller!.text, '482913');
      expect(text.keyboardType, TextInputType.number);
      await tester.tap(find.byKey(const Key('childSetupSubmit')));
      await tester.pumpAndSettle();
      expect(repo.linkCalls.single, (code: '482913', linkId: null));
      expect(find.text('keşfet'), findsOneWidget);
    });

    testWidgets('eksik kod ve geçersiz kod alanın altında yazar', (tester) async {
      await pump(tester, screen());
      await tester.enterText(find.byKey(const Key('childSetupCode')), '123');
      await tester.tap(find.byKey(const Key('childSetupSubmit')));
      await tester.pump();
      expect(find.text('Kod 6 rakam olmalı.'), findsOneWidget);
      expect(repo.linkCalls, isEmpty);

      repo.links.add(const Failure(ValidationException(code: ChildProfileCodes.codeInvalid)));
      await tester.enterText(find.byKey(const Key('childSetupCode')), '000000');
      await tester.tap(find.byKey(const Key('childSetupSubmit')));
      await tester.pump();
      expect(find.text('Kod geçersiz ya da süresi doldu.'), findsOneWidget);
    });

    testWidgets('cihaz sınırı: cihaz adları ve "Tekrar dene"', (tester) async {
      repo.links.add(const Failure(deviceLimitError));
      await pump(tester, screen());
      await tester.enterText(find.byKey(const Key('childSetupCode')), '482913');
      await tester.tap(find.byKey(const Key('childSetupSubmit')));
      await tester.pump();
      expect(find.textContaining('Cihaz sınırı dolu (3 cihaz)'), findsOneWidget);
      expect(find.text('Redmi Note 13'), findsOneWidget);
      expect(find.text('iPad'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('childSetupRetry')));
      await tester.tap(find.byKey(const Key('childSetupRetry')));
      await tester.pumpAndSettle();
      expect(repo.linkCalls, hasLength(2));
      expect(find.text('keşfet'), findsOneWidget);
    });

    testWidgets('oturum açıksa önce "Çıkış yap"', (tester) async {
      await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'v', firstName: 'A', lastName: 'B'));
      await pump(tester, screen());
      expect(find.text('Önce çıkış yap'), findsOneWidget);
      expect(find.byKey(const Key('childSetupSignOut')), findsOneWidget);
      expect(find.byKey(const Key('childSetupCode')), findsNothing);
    });
  });

  group('Veli: cihaz bağla', () {
    late DateTime now;

    Widget screen({ChildDeviceLinkMode mode = ChildDeviceLinkMode.code}) =>
        ChildDeviceLinkView(childId: 'c-1', mode: mode, repository: repo, now: () => now, tick: const Duration(seconds: 1));

    setUp(() {
      now = DateTime.utc(2026, 12, 21, 10);
      repo.now = () => now;
    });

    testWidgets('metin uçtan gelir; beyan zorunlu; kod + QR + geri sayım; süre bitince "Yeni kod al"', (tester) async {
      await pump(tester, screen());
      expect(find.text('Panelden gelen metin.'), findsOneWidget);
      expect(find.text('Çocuk profili metni'), findsOneWidget);
      await tester.tap(find.byKey(const Key('childLinkSubmit')));
      await tester.pump();
      expect(find.text('Devam etmek için beyanı işaretleyin.'), findsOneWidget);
      expect(repo.codeCalls, isEmpty);

      await tester.tap(find.byKey(const Key('childLinkDeclaration')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('childLinkSubmit')));
      await tester.pump();
      expect(repo.codeCalls.single.consentTextId, 'm-1');
      expect(find.text('482 913'), findsOneWidget);
      expect(find.text('Kalan süre: 05:00'), findsOneWidget);

      now = now.add(const Duration(minutes: 2, seconds: 30));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Kalan süre: 02:30'), findsOneWidget);

      now = now.add(const Duration(minutes: 3));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Kodun süresi doldu.'), findsOneWidget);

      repo.codes.add(Success(linkCode(now.add(const Duration(minutes: 5)), code: '771204')));
      await tester.tap(find.byKey(const Key('childLinkNewCode')));
      await tester.pump();
      expect(find.text('771 204'), findsOneWidget);
      expect(find.text('Kalan süre: 05:00'), findsOneWidget);
      expect(repo.codeCalls, hasLength(2));
    });

    testWidgets('aydinlatma_yok: özellik kapalı yazar, beyan/kod yok', (tester) async {
      repo.texts.add(const Failure(NotFoundException(code: ChildProfileCodes.disclosureMissing)));
      await pump(tester, screen());
      expect(find.text('Cihaz bağlama şu an kullanılamıyor.'), findsOneWidget);
      expect(find.byKey(const Key('childLinkSubmit')), findsNothing);
    });

    testWidgets('merkez_hesabi_gerekli: "Çocukları yenile" sonuçla kapanır', (tester) async {
      repo.codes.add(const Failure(ValidationException(code: ChildProfileCodes.centralAccountRequired)));
      String? result;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (c, _) => Scaffold(
              body: TextButton(
                onPressed: () async => result = await GoRouter.of(c).push<String>('/bagla'),
                child: const Text('aç'),
              ),
            ),
          ),
          GoRoute(path: '/bagla', builder: (_, _) => screen()),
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
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('childLinkDeclaration')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('childLinkSubmit')));
      await tester.pump();
      expect(find.text('Bu çocuğun Bursa Hesabı bilgisi eksik. Önce çocukları yenileyin.'), findsOneWidget);
      await tester.tap(find.text('Çocukları yenile'));
      await tester.pumpAndSettle();
      expect(result, ChildDeviceLinkResult.syncChildren);
    });

    testWidgets('B4 · cihaz_siniri (veli): cihaz adları + "Cihaz kaldır" çocuğun cihaz listesine döner', (tester) async {
      repo.codes.add(const Failure(deviceLimitError));
      String? result;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (c, _) => Scaffold(
              body: TextButton(onPressed: () async => result = await GoRouter.of(c).push<String>('/bagla'), child: const Text('aç')),
            ),
          ),
          GoRoute(path: '/bagla', builder: (_, _) => screen()),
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
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('childLinkDeclaration')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('childLinkSubmit')));
      await tester.pump();
      expect(find.text('iPad'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('childLinkManageDevices')));
      await tester.tap(find.byKey(const Key('childLinkManageDevices')));
      await tester.pumpAndSettle();
      expect(result, ChildDeviceLinkResult.manageDevices);
    });

    testWidgets('ata: güçlü onaydan sonra istek; başarıda Keşfet', (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => screen(mode: ChildDeviceLinkMode.assign)),
          GoRoute(path: '/kesfet', builder: (_, _) => const Scaffold(body: Text('keşfet'))),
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
      await tester.tap(find.byKey(const Key('childLinkDeclaration')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('childLinkSubmit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bu cihazdaki oturumun kapanacak, cihaz çocuğun profiliyle açılacak'), findsOneWidget);
      expect(repo.assignCalls, isEmpty);
      await tester.tap(find.text('Cihazı ata').last);
      await tester.pumpAndSettle();
      expect(repo.assignCalls.single, (childId: 'c-1', consentTextId: 'm-1'));
      expect(find.text('keşfet'), findsOneWidget);
    });
  });
}
