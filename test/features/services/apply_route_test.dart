import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/features/services/services_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('seçimsiz açılan başvuru bağlantısı program sayfasına gider (kişi ve seans orada seçilir)', (tester) async {
    final router = GoRouter(
      initialLocation: Routes.apply('p-1'),
      routes: [
        ...servicesRootRoutes.whereType<GoRoute>().where((r) => r.path.startsWith('/basvuru/')),
        GoRoute(path: Routes.event('p-1'), builder: (_, _) => const Scaffold(body: Text('program-sayfasi'))),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('program-sayfasi'), findsOneWidget);
  });
}
