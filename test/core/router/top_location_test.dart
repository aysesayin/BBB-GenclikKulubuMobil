import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/router/top_location.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Kutlama kartının "sessiz yol" ve "görev ekranından çıkış" kontrolü ekrandaki sayfanın yolunu [topLocation] ile okur:
/// ödeme, satın al ve görev ekranları `push` ile açılır ve go_router `push`'ta [RouteMatchList.uri]'yi değiştirmez.
void main() {
  testWidgets('push edilen sayfa (kabuk içinde de) en üstteki yol olur; pop eskisine döner', (tester) async {
    final router = GoRouter(
      initialLocation: '/kesfet',
      routes: [
        GoRoute(path: '/odeme', builder: (_, _) => const Text('odeme')),
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => shell,
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: '/kesfet', builder: (_, _) => const Text('kesfet'))]),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/buan',
                  builder: (_, _) => const Text('buan'),
                  routes: [GoRoute(path: 'izle', builder: (_, _) => const Text('izle'))],
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    // app.dart gibi: yönlendirici her değiştiğinde ekrandaki yol okunur.
    final seen = <String>[];
    RouteMatchList config() => router.routerDelegate.currentConfiguration;
    router.routerDelegate.addListener(() => seen.add(topLocation(config()).path));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(topLocation(config()).path, '/kesfet');

    unawaited(router.push('/odeme'));
    await tester.pumpAndSettle();
    expect(config().uri.path, '/kesfet', reason: 'go_router push adresi değiştirmez');
    expect(topLocation(config()).path, '/odeme');

    router.pop();
    await tester.pumpAndSettle();
    expect(topLocation(config()).path, '/kesfet');

    router.go('/buan');
    await tester.pumpAndSettle();
    unawaited(router.push('/buan/izle?gorev=v1'));
    await tester.pumpAndSettle();
    expect(config().uri.path, '/buan');
    expect(topLocation(config()).toString(), '/buan/izle?gorev=v1');

    router.pop();
    await tester.pumpAndSettle();
    expect(topLocation(config()).path, '/buan');

    expect(seen, containsAllInOrder(['/odeme', '/kesfet', '/buan', '/buan/izle', '/buan']));
  });
}
