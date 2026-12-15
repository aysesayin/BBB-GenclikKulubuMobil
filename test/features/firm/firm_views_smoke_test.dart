import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/point_movement.dart';
import 'package:bbb_genclik_kulubu_app/data/models/firm/firm.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/firm_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/view/league_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/child_league_section.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view/firm_invite_view.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view/firm_panel_view.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view/firm_qr_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/point_movements/view/point_movements_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../buan/buan_fixtures.dart';
import 'firm_mocks.dart';

/// Firma paneli, kasada QR, davet, puan hareketleri ve lig ekranındaki veli bölümü: açık/koyu temada taşmadan çizilir.
void main() {
  late MockFirmRepository firms;
  late MockBuanRepository buan;
  late UiPrefsController prefs;

  setUpAll(() async {
    registerFallbackValue(BuanLeagueScope.global);
    await initializeDateFormatting('tr');
    SharedPreferences.setMockInitialValues({});
    prefs = UiPrefsController(await CacheStore.create());
    firms = MockFirmRepository();
    buan = MockBuanRepository(balance: 420);
    sl
      ..registerSingleton<FirmRepository>(firms)
      ..registerSingleton<BuanRepository>(buan);
  });

  tearDownAll(() async => sl.reset());

  setUp(() {
    when(firms.loadMemberships).thenAnswer((_) async => const Success([firmA, firmB]));
    when(() => firms.panel(any())).thenAnswer((_) async => const Success(panelA));
    when(() => firms.usages(any())).thenAnswer((_) async => Success([usage1]));
    final server = DateTime.utc(2026, 12, 11, 12);
    when(() => firms.qr(any(), any())).thenAnswer(
      (_) async => Success(FirmQr(content: 'https://site/firsat-okut#k=1', shortCode: '482913', expiresAt: server.add(const Duration(seconds: 30)), serverNow: server)),
    );
    when(() => firms.inviteInfo(any())).thenAnswer(
      (_) async => Success(FirmInvite(firmName: 'Kahve Durağı', personName: 'Ayşe', expiresAt: DateTime(2026, 12, 14, 9))),
    );
    when(buan.giftMarketEnabled).thenAnswer((_) async => true);
  });

  Future<void> pump(WidgetTester tester, Widget view, {bool dark = false}) async {
    tester.view.physicalSize = const Size(360, 740) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: view,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('firma paneli: firma seçimi, fırsat, kullanım ve eski kod alanı', (tester) async {
    for (final dark in [false, true]) {
      await pump(tester, const FirmPanelView(), dark: dark);
      expect(find.text('Firma paneli'), findsOneWidget);
      expect(find.text('Kitap Evi'), findsOneWidget);
      expect(find.text('QR\'ı göster'), findsOneWidget);
      expect(find.text('+25 BU\'AN'), findsWidgets);
      await tester.scrollUntilVisible(find.text('Eski kodu doğrula'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('Ay*** Y.', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    }
  });

  testWidgets('firma paneli: üstte QR sayfası açıkken kullanımlar yoklanmaz; dönünce hemen okunur', (tester) async {
    await pump(tester, const FirmPanelView());
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink())));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // geçiş bitti: panel TickerMode(false) altında
    clearInteractions(firms);
    await tester.pump(const Duration(seconds: 12));
    verifyNever(() => firms.usages(any()));

    nav.pop();
    await tester.pump();
    verify(() => firms.usages('f1')).called(1);
    await tester.pump(const Duration(seconds: 1));
    await close(tester);
  });

  testWidgets('firma yetkilisi değil → davet bağlantısı girişi', (tester) async {
    when(firms.loadMemberships).thenAnswer((_) async => const Success(<FirmSummary>[]));
    await pump(tester, const FirmPanelView());
    expect(find.text('Firma yetkilisi değilsin'), findsOneWidget);
    expect(find.text('Davet bağlantım var'), findsOneWidget);
    await close(tester);
  });

  testWidgets('kasada QR: kısa kod ve sayaç', (tester) async {
    await pump(tester, const FirmQrView(firmId: 'f1', offerId: 'o1', title: 'Filtre kahve %20'));
    expect(find.text('482 913'), findsOneWidget);
    expect(find.textContaining('sn içinde yenilenir'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('davet: bağlantıyla açılınca bilgi ve kabul düğmesi', (tester) async {
    await pump(tester, FirmInviteView(code: 'K' * 43));
    expect(find.text('Daveti kabul et'), findsOneWidget);
    expect(find.textContaining('Ayşe, Kahve Durağı firmasının yetkilisi'), findsOneWidget);
    await close(tester);
  });

  testWidgets('puan hareketleri: harcanabilir bakiye ve türler; 503 → sayfa Puanlarım\'a döner ("Yakında" yok)', (tester) async {
    when(() => buan.pointMovements(page: any(named: 'page'))).thenAnswer(
      (_) async => Success(
        PointMovementPage(
          items: [
            PointMovement(id: 'a', type: PointMovementType.earn, amount: 50, title: 'Kitap oku', at: DateTime.now()),
            PointMovement(id: 'b', type: PointMovementType.expiry, amount: -20, at: DateTime.now()),
          ],
        ),
      ),
    );
    await pump(tester, const PointMovementsView());
    expect(find.text('Harcanabilir: 420 BU\'AN'), findsOneWidget);
    expect(find.text('Kitap oku'), findsOneWidget);
    expect(find.text('Süresi doldu'), findsOneWidget);
    await close(tester);

    when(() => buan.pointMovements(page: any(named: 'page'))).thenAnswer((_) async => const Failure(MaintenanceException(code: 'hediye.kapali')));
    final router = GoRouter(
      initialLocation: Routes.pointMovements,
      routes: [
        GoRoute(path: Routes.points, builder: (_, _) => const Scaffold(body: Text('Puanlarım sayfası'))),
        GoRoute(path: Routes.pointMovements, builder: (_, _) => const PointMovementsView()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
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
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Puanlarım sayfası'), findsOneWidget);
    expect(find.byType(PointMovementsView), findsNothing);
    expect(find.textContaining('akında'), findsNothing);
    await close(tester);
  });

  testWidgets('lig: veli bölümü çocukları gösterir (hesabı olmayan için not, katılmayan için onay)', (tester) async {
    when(() => buan.leaderboard(scope: any(named: 'scope'), districtId: any(named: 'districtId'))).thenAnswer((_) async => Success(league()));
    when(buan.childLeagues).thenAnswer(
      (_) async => const Success([
        BuanChildLeague(childId: 'c1', name: 'Deniz', hasAccount: true),
        BuanChildLeague(childId: 'c2', name: 'Ece'),
      ]),
    );
    await pump(tester, const LeagueView());
    await tester.scrollUntilVisible(find.byType(ChildLeagueSection), 300);
    await tester.pump();
    expect(find.text('Çocuklarının lig katılımı'), findsOneWidget);
    expect(find.text('Deniz için lig katılımını onaylıyorum.'), findsOneWidget);
    expect(find.textContaining('en az bir kez giriş yapması gerekir'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
