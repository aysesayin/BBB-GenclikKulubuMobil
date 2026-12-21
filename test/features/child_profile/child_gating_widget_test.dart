import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/child_access_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/core/router/main_shell.dart';
import 'package:bbb_genclik_kulubu_app/core/session/child_access_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/view/child_blocked_view.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/widgets/child_restriction_listener.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/widgets/sign_out_reason_notice.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view_model/event_detail_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_apply_bar.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_shortcuts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends SessionController {
  _SignedIn(CacheStore cache) : super(secure: SecureStorage(), cache: cache);
  @override
  bool get isGuest => false;
  @override
  bool get isAuthenticated => true;
}

/// Çocuk oturumunda giriş noktaları: veliye ait (ödeme, başvuru, kupon…) ve izni kapalı bölüm çizilmez.
void main() {
  late CacheStore cache;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
  });

  Future<ChildAccessController> controllerWith(ChildAccess access) async {
    final c = ChildAccessController(session: _SignedIn(cache), fetch: () async => Success(access));
    await c.refresh();
    addTearDown(c.dispose);
    return c;
  }

  Future<void> pump(WidgetTester tester, Widget child, {ChildAccess access = ChildAccess.adult}) async {
    final controller = await controllerWith(access);
    await tester.pumpWidget(
      ChildAccessScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('sekmeler: FIRSAT ve BUAN kapalı çocukta Fırsatlar ve BUAN yok; izin gelince çizilir', (tester) async {
    final controller = await controllerWith(const ChildAccess(isChild: true, permissions: {ChildPermission.game}));
    Widget app() => ChildAccessScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(bottomNavigationBar: AppTabBar(index: 0, onTap: (_) {})),
      ),
    );
    await tester.pumpWidget(app());
    expect(find.text('Keşfet'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Fırsatlar'), findsNothing);
    expect(find.text('BUAN'), findsNothing);
    expect(AppTabBar.hiddenTabsFor(controller.access), {1, 3});
    expect(AppTabBar.hiddenTabsFor(ChildAccess.adult), isEmpty);
  });

  testWidgets('Keşfet kısayolları: çocukta kupon ve izni kapalı oyun yok; etkinlik ve (salt okunur) başvurular kalır', (tester) async {
    const items = [
      HomeShortcut(id: 's1', label: 'Başvurularım', icon: 'ticket', link: AppLink(type: 'applications')),
      HomeShortcut(id: 's2', label: 'Kuponlarım', icon: 'coupon', link: AppLink(type: 'coupons')),
      HomeShortcut(id: 's3', label: 'Oyunlar', icon: 'game', link: AppLink(type: 'games')),
      HomeShortcut(id: 's4', label: 'Etkinlikler', icon: 'calendar', link: AppLink(type: 'events')),
      HomeShortcut(id: 's5', label: 'Fırsatlar', icon: 'tag', link: AppLink(type: 'opportunities')),
    ];
    await pump(tester, const HomeShortcuts(items: items), access: const ChildAccess(isChild: true, permissions: {ChildPermission.opportunity}));
    expect(find.text('Etkinlikler'), findsOneWidget);
    expect(find.text('Fırsatlar'), findsOneWidget);
    expect(find.text('Başvurularım'), findsOneWidget);
    expect(find.text('Kuponlarım'), findsNothing);
    expect(find.text('Oyunlar'), findsNothing);

    await pump(tester, const HomeShortcuts(items: items));
    for (final s in items) {
      expect(find.text(s.label), findsOneWidget, reason: 'yetişkin: ${s.label}');
    }
  });

  testWidgets('etkinlik alt çubuğu: çocukta "Başvur" yok, takvim kalır', (tester) async {
    await pump(tester, EventApplyBar(cta: EventCta.apply, busy: false, onApply: () {}, onCalendar: () {}, showApply: false));
    expect(find.text('Başvur'), findsNothing);
    expect(find.bySemanticsLabel('Takvime ekle'), findsWidgets);
    await pump(tester, EventApplyBar(cta: EventCta.apply, busy: false, onApply: () {}, onCalendar: () {}));
    expect(find.text('Başvur'), findsOneWidget);
  });

  testWidgets('kapalı ekran: veliye ait ve izin kapalı metinleri', (tester) async {
    await pump(tester, const ChildBlockedView());
    expect(find.text('Bu işlemi velin yapabilir'), findsOneWidget);
    expect(find.textContaining('velin kendi hesabından yapar'), findsOneWidget);
    expect(find.text("Keşfet'e dön"), findsOneWidget);
    expect(find.text('Velini davet et'), findsNothing);
    await pump(tester, const ChildBlockedView(permission: ChildPermission.game));
    expect(find.text('Bu bölüm şu an kapalı'), findsOneWidget);
    expect(find.textContaining('bölümünü kapattı'), findsOneWidget);
  });

  testWidgets('kapalı ekran: velisi bağlı olmayan çocuğa "Velini davet et" (sözleşme §4.2); bölüm kapalıysa yok', (tester) async {
    const noParent = ChildAccess(isChild: true, permissions: {}, parentLinked: false);
    await pump(tester, const ChildBlockedView(access: noParent));
    expect(find.textContaining('Henüz bağlı bir velin yok'), findsOneWidget);
    expect(find.text('Velini davet et'), findsOneWidget);
    expect(find.text("Keşfet'e dön"), findsOneWidget, reason: 'ikincil düğme');
    await pump(tester, const ChildBlockedView(access: noParent, permission: ChildPermission.game));
    expect(find.text('Velini davet et'), findsNothing);
  });

  testWidgets('etkinlik alt çubuğu çocukta "Başvur" yerine veli notu', (tester) async {
    await pump(
      tester,
      EventApplyBar(cta: EventCta.apply, busy: false, onApply: () {}, onCalendar: () {}, showApply: false),
      access: const ChildAccess(isChild: true, permissions: {}),
    );
    expect(find.byKey(const Key('childParentNote')), findsOneWidget);
    expect(find.text('Bu işlemi velin yapabilir'), findsOneWidget);
  });

  testWidgets('giriş ekranı notu: neden bir kez söylenir ve oturumdan silinir', (tester) async {
    final session = SessionController(secure: SecureStorage(), cache: cache)
      ..noteRejection(code: 'oturum.gecersiz', cause: ChildProfileCodes.sessionClosed);
    await pump(tester, SignOutReasonNotice(session: session));
    expect(find.text('Velin bu cihazın bağlantısını kaldırdı.'), findsOneWidget);
    expect(session.signOutReason, isNull);

    session.noteRejection(code: ChildProfileCodes.profileExpired);
    await pump(tester, SignOutReasonNotice(key: UniqueKey(), session: session));
    expect(find.textContaining('18 yaşını doldurduğun için genç üyeliğin sona erdi.'), findsOneWidget);

    await pump(tester, SignOutReasonNotice(key: UniqueKey(), session: session));
    expect(find.textContaining('18 yaşını doldurduğun için'), findsNothing);
  });

  testWidgets('"Profilden çık" sonrası giriş ekranı "Profilden çıkıldı." der (site ?neden=cikis)', (tester) async {
    final session = SessionController(secure: SecureStorage(), cache: cache);
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'c', firstName: 'E', lastName: 'K'));
    await session.signOutConfirmed(reason: ChildProfileCodes.leftProfile);
    await pump(tester, SignOutReasonNotice(session: session));
    expect(find.text('Profilden çıkıldı.'), findsOneWidget);
  });
  testWidgets('ortak "Velinin işi" kutusu: GET dışı kısıt 403\'ünde bir kez açılır; GET\'te açılmaz', (tester) async {
    final controller = await controllerWith(const ChildAccess(isChild: true, permissions: {}));
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (_, child) => ChildRestrictionListener(controller: controller, navigatorKey: navigatorKey, child: child!),
        home: const Scaffold(body: Text('ekran')),
      ),
    );
    controller.onRestricted(const ChildRestriction(code: ChildProfileCodes.parentRequired, method: 'GET'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('childRestrictionSheet')), findsNothing);

    controller
      ..onRestricted(const ChildRestriction(code: ChildProfileCodes.parentRequired, method: 'POST'))
      ..onRestricted(const ChildRestriction(code: ChildProfileCodes.parentRequired, method: 'POST'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('childRestrictionSheet')), findsOneWidget);
    expect(find.text('Velinin işi'), findsOneWidget);
    expect(find.text('Bu işlemi velin yapabilir'), findsOneWidget);
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('childRestrictionSheet')), findsNothing);

    controller.onRestricted(const ChildRestriction(code: ChildProfileCodes.permissionOff, permission: 'OYUN', method: 'PUT'));
    await tester.pumpAndSettle();
    expect(find.text('Bu bölüm şu an kapalı'), findsOneWidget);
  });
}
