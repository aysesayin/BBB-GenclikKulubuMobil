import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  test('Gençlik Merkezleri kısayolu tek merkeze değil listeye açılır', () {
    expect(routeForLink(const AppLink(type: 'youthCenters')), Routes.youthCenters);
  });

  test('izle kazan bağlantısı görev koduyla o videoyu, kodsuz ilk videoyu açar', () {
    expect(routeForLink(const AppLink(type: 'watchEarn', id: 'video-1')), Routes.watchEarnFor('video-1'));
    expect(routeForLink(const AppLink(type: 'watchEarn')), Routes.watchEarn);
  });

  test('cevapla ve çek kazan bağlantısı görev koduyla o görevi, kodsuz ilk görevi açar', () {
    expect(routeForLink(const AppLink(type: 'quiz', id: 'bilgi-yarismasi')), '${Routes.quiz}?gorev=bilgi-yarismasi');
    expect(routeForLink(const AppLink(type: 'quiz', id: '')), Routes.quiz);
    expect(routeForLink(const AppLink(type: 'quiz')), Routes.quiz);
    expect(routeForLink(const AppLink(type: 'photoReport', id: 'cek & kazan')), '${Routes.photoReport}?gorev=cek+%26+kazan');
    expect(routeForLink(const AppLink(type: 'photoReport')), Routes.photoReport);
  });

  testWidgets('içerikten gelen Bursa Hesabı bağlantısı dışarıda açılmaz; Hesap Ayarları açılır', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => openLink(context, const AppLink(type: 'web', id: 'https://hesap.bursa.bel.tr/profil/telefon')),
              child: const Text('aç'),
            ),
          ),
        ),
        GoRoute(path: Routes.settings, builder: (_, _) => const Scaffold(body: Text('ayarlar'))),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    expect(find.text('ayarlar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('https olmayan ya da bozuk web bağlantısı yok sayılır', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    openLink(ctx, const AppLink(type: 'web', id: 'http://hesap.bursa.bel.tr/'));
    openLink(ctx, const AppLink(type: 'web', id: '::bozuk::'));
    openLink(ctx, const AppLink(type: 'web'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
