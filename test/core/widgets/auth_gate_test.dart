import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/auth_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../features/opportunities/test_app.dart';

/// Yumuşak duvardan "Giriş yap" misafirin bulunduğu sayfayı `from` ile girişe taşır (F11).
void main() {
  testWidgets('misafir: duvardan girişe geçince bulunduğu sayfa from olarak taşınır', (tester) async {
    await pumpTestApp(
      tester,
      session: await testSession(member: false),
      initial: '/deneme/42?sekme=2',
      routes: [
        GoRoute(
          path: '/deneme/:id',
          builder: (context, _) => Scaffold(body: TextButton(onPressed: () => AuthGate.show(context), child: const Text('aç'))),
        ),
        GoRoute(path: Routes.login, builder: (_, s) => Scaffold(body: Text('from=${s.uri.queryParameters['from']}'))),
      ],
    );
    await tester.tap(find.text('aç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Giriş yap'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('from=/deneme/42?sekme=2'), findsOneWidget);
    await disposeApp(tester);
  });

  // Etkinlik/fırsat detayları listeden ya da Keşfet'ten push ile açılır; push router uri'sini değiştirmez.
  testWidgets('misafir: push ile açılan detaydan girişe geçince detay from olarak taşınır', (tester) async {
    await pumpTestApp(
      tester,
      session: await testSession(member: false),
      initial: Routes.home,
      routes: [
        GoRoute(
          path: Routes.home,
          builder: (context, _) => Scaffold(body: TextButton(onPressed: () => context.push('/deneme/42'), child: const Text('detay'))),
        ),
        GoRoute(
          path: '/deneme/:id',
          builder: (context, _) => Scaffold(body: TextButton(onPressed: () => AuthGate.show(context), child: const Text('aç'))),
        ),
        GoRoute(path: Routes.login, builder: (_, s) => Scaffold(body: Text('from=${s.uri.queryParameters['from']}'))),
      ],
    );
    await tester.tap(find.text('detay'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('aç'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Giriş yap'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('from=/deneme/42'), findsOneWidget);
    await disposeApp(tester);
  });
}
