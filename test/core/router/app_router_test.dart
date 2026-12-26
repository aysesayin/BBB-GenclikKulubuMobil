import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/app_router.dart';
import 'package:bbb_genclik_kulubu_app/core/router/not_found_view.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/home/view/home_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../audit/overflow_harness.dart';

/// Uygulamanın yönlendiricisi: açılış yolu platformdan alınmaz, eşleşmeyen yol kendi ekranımıza düşer.
void main() {
  setUpAll(setUpAudit);

  testWidgets('platformun verdiği ilk yol (dış intent\'teki "route") açılışı atlatmaz', (tester) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/firsat';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final router = createRouter(sl<SessionController>());
    addTearDown(router.dispose);
    expect(router.routeInformationProvider.value.uri.path, Routes.splash);
  });

  testWidgets('bilinmeyen yol: "sayfa bulunamadı" ekranı, hata metni ve yol yok; düğme ana sayfaya götürür', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = createRouter(sl<SessionController>())..go('/boyle-bir-yol-yok');
    await tester.pumpWidget(AuditApp(router));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(NotFoundView), findsOneWidget);
    expect(find.text('Sayfa bulunamadı'), findsOneWidget);
    expect(find.textContaining('GoException'), findsNothing);
    expect(find.textContaining('boyle-bir-yol-yok'), findsNothing);

    await tester.tap(find.text("Keşfet'e dön"));
    // Maskot ve ana sayfa sürekli hareket eder: pumpAndSettle bitmez.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(router.routerDelegate.currentConfiguration.uri.path, Routes.home);
    expect(find.byType(NotFoundView), findsNothing);
    expect(find.byType(HomeView), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    await tester.pump(const Duration(seconds: 30));
  });
}
