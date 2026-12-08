import 'package:bbb_genclik_kulubu_app/core/services/oidc_browser_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bursa Hesabı turu uygulama içi pencerede: dönüş adresinin tanınması, sonucun okunması, pencerenin açılıp kapanması.
void main() {
  final returnUrl = Uri.parse('https://genclik.test/giris/donus');
  final mobileReturnUrl = Uri.parse('https://genclik.test/uygulama/giris-donus');
  Uri authorizeUrl(String state) => Uri.parse('https://hesap.test/connect/authorize?client_id=gk&state=$state');
  Uri back(Uri base, Map<String, String> q) => base.replace(queryParameters: q);

  group('OidcReturnMatcher', () {
    final m = OidcReturnMatcher([mobileReturnUrl, returnUrl]);

    test('iki dönüş adresi sorgu ve sondaki / ile tanınır', () {
      expect(m.matches(back(returnUrl, {'code': 'k', 'state': 's'})), isTrue);
      expect(m.matches(Uri.parse('https://genclik.test/giris/donus/')), isTrue);
      expect(m.matches(back(mobileReturnUrl, {'code': 'k', 'state': 's'})), isTrue);
    });

    test('başka yol, başka alan ya da http(s) olmayan adres dönüş değildir', () {
      expect(m.matches(Uri.parse('https://genclik.test/odeme/donus/12')), isFalse, reason: '3D Secure dönüşü durdurulmaz');
      expect(m.matches(Uri.parse('https://genclik.test/giris')), isFalse);
      expect(m.matches(Uri.parse('https://hesap.test/giris/donus?code=k&state=s')), isFalse);
      expect(m.matches(Uri.parse('genclik://genclik.test/giris/donus?code=k&state=s')), isFalse);
    });
  });

  group('readOidcReturn', () {
    test('code ve state okunur', () {
      final r = readOidcReturn(back(returnUrl, {'code': 'k1', 'state': 's1'}), expectedState: 's1');
      expect((r.code, r.state), ('k1', 's1'));
    });

    test('merkezin hatası (ör. vazgeçildi) OidcCancelled', () {
      expect(
        () => readOidcReturn(back(returnUrl, {'error': 'access_denied', 'state': 's1'}), expectedState: 's1'),
        throwsA(isA<OidcCancelled>().having((e) => e.reason, 'reason', 'access_denied')),
      );
    });

    test('eksik dönüş OidcCancelled', () {
      expect(() => readOidcReturn(back(returnUrl, {'state': 's1'}), expectedState: 's1'), throwsA(isA<OidcCancelled>()));
      expect(() => readOidcReturn(back(returnUrl, {'code': 'k1'})), throwsA(isA<OidcCancelled>()));
    });

    test('başka state taşıyan dönüş bu tura ait değil', () {
      expect(
        () => readOidcReturn(back(returnUrl, {'code': 'k1', 'state': 'yabanci'}), expectedState: 's1'),
        throwsA(isA<OidcCancelled>().having((e) => e.reason, 'reason', 'state')),
      );
    });

    test('yetkilendirme adresinde state yoksa karşılaştırılmaz', () {
      expect(readOidcReturn(back(returnUrl, {'code': 'k1', 'state': 's9'})).state, 's9');
    });
  });

  group('WebViewOidcBrowserFlow', () {
    late GlobalKey<NavigatorState> key;
    late List<Uri> opened;
    late Uri? Function() reply;
    late int cleared;

    WebViewOidcBrowserFlow flow({Future<void> Function()? clearCookies}) => WebViewOidcBrowserFlow(
      navigatorKey: key,
      returnUrls: [mobileReturnUrl, returnUrl],
      page: (url, matcher) {
        opened.add(url);
        return _FakePage(reply);
      },
      clearCookies: clearCookies ?? () async => cleared++,
    );

    setUp(() {
      key = GlobalKey<NavigatorState>();
      opened = [];
      reply = () => null;
      cleared = 0;
    });

    Future<void> pumpApp(WidgetTester tester) =>
        tester.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold(body: Text('giriş ekranı'))));

    testWidgets('pencere açılır; dönüş yakalanınca kapanır ve code/state döner', (tester) async {
      await pumpApp(tester);
      reply = () => back(mobileReturnUrl, {'code': 'k1', 'state': 's1'});
      final pending = flow().authorize(authorizeUrl('s1'));
      await tester.pumpAndSettle();
      expect(opened.single, authorizeUrl('s1'));
      expect(find.text('dön'), findsOneWidget);

      await tester.tap(find.text('dön'));
      await tester.pumpAndSettle();
      final r = await pending;
      expect((r.code, r.state), ('k1', 's1'));
      expect(find.text('dön'), findsNothing);
      expect(find.text('giriş ekranı'), findsOneWidget);
    });

    testWidgets('kişi pencereyi kapatırsa OidcCancelled', (tester) async {
      await pumpApp(tester);
      final check = expectLater(
        flow().authorize(authorizeUrl('s1')),
        throwsA(isA<OidcCancelled>().having((e) => e.reason, 'reason', 'closed')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('kapat'));
      await tester.pumpAndSettle();
      await check;
    });

    testWidgets('dönüş başka bir tura aitse (state farklı) oturum açılmaz', (tester) async {
      await pumpApp(tester);
      reply = () => back(returnUrl, {'code': 'k1', 'state': 'baska'});
      final check = expectLater(flow().authorize(authorizeUrl('s1')), throwsA(isA<OidcCancelled>()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('dön'));
      await tester.pumpAndSettle();
      await check;
    });

    testWidgets('pencere açıkken ikinci tur reddedilir, ilki sürer', (tester) async {
      await pumpApp(tester);
      reply = () => back(returnUrl, {'code': 'k1', 'state': 's1'});
      final f = flow();
      final first = f.authorize(authorizeUrl('s1'));
      await tester.pumpAndSettle();
      await expectLater(
        f.authorize(authorizeUrl('s2')),
        throwsA(isA<OidcCancelled>().having((e) => e.reason, 'reason', 'busy')),
      );
      expect(opened, hasLength(1));

      await tester.tap(find.text('dön'));
      await tester.pumpAndSettle();
      expect((await first).code, 'k1');
    });

    test('gezgin hazır değilse OidcCancelled', () async {
      await expectLater(flow().authorize(authorizeUrl('s1')), throwsA(isA<OidcCancelled>()));
    });

    test('çıkış pencerenin çerezlerini siler; silinemezse çıkış yine biter', () async {
      await flow().signOut();
      expect(cleared, 1);
      await flow(clearCookies: () async => throw StateError('çerez deposu')).signOut();
    });
  });
}

/// Pencerenin yerine: "dön" yakalanmış dönüş adresiyle, "kapat" sonuçsuz kapanır.
class _FakePage extends StatelessWidget {
  const _FakePage(this.reply);
  final Uri? Function() reply;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(onPressed: () => Navigator.of(context).pop(reply()), child: const Text('dön')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('kapat')),
      ],
    ),
  );
}
