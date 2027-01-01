import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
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

    test('şifresiz (http) dönüş yakalanmaz: kod ve state yolda okunabilirdi', () {
      expect(m.matches(Uri.parse('http://genclik.test/giris/donus?code=k&state=s')), isFalse);
      expect(m.matches(Uri.parse('http://genclik.test/uygulama/giris-donus?code=k&state=s')), isFalse);
    });

    test('başka yol, başka alan ya da http(s) olmayan adres dönüş değildir', () {
      expect(m.matches(Uri.parse('https://genclik.test/odeme/donus/12')), isFalse, reason: '3D Secure dönüşü durdurulmaz');
      expect(m.matches(Uri.parse('https://genclik.test/giris')), isFalse);
      expect(m.matches(Uri.parse('https://hesap.test/giris/donus?code=k&state=s')), isFalse);
      expect(m.matches(Uri.parse('genclik://genclik.test/giris/donus?code=k&state=s')), isFalse);
    });
  });

  test('uygulamanın dönüş listesi: güncel alan ve kapanan test alanı, yalnız iki dönüş yolu', () {
    final m = OidcReturnMatcher(ApiConfig.oidcReturnUrls);
    expect(m.matches(Uri.parse('https://bbbgenclikkulubu.com/uygulama/giris-donus?code=k&state=s')), isTrue);
    expect(m.matches(Uri.parse('https://bbbgenclikkulubu.com/giris/donus?code=k&state=s')), isTrue);
    expect(m.matches(Uri.parse('https://genclik.bursa.bel.tr/uygulama/giris-donus?code=k&state=s')), isTrue);
    expect(m.matches(Uri.parse('https://bbbgenclikkulubu.com/hesabim')), isFalse);
    expect(m.matches(Uri.parse('https://www.bbbgenclikkulubu.com.kotu.test/giris/donus?code=k&state=s')), isFalse);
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
      expect(() => readOidcReturn(back(returnUrl, {'code': 'k1'}), expectedState: 's1'), throwsA(isA<OidcCancelled>()));
    });

    test('başka state taşıyan dönüş bu tura ait değil', () {
      expect(
        () => readOidcReturn(back(returnUrl, {'code': 'k1', 'state': 'yabanci'}), expectedState: 's1'),
        throwsA(isA<OidcCancelled>().having((e) => e.reason, 'reason', 'state')),
      );
    });

    test('yetkilendirme adresinde state yoksa hiçbir dönüş kabul edilmez', () {
      for (final expected in [null, '']) {
        expect(
          () => readOidcReturn(back(returnUrl, {'code': 'k1', 'state': 's9'}), expectedState: expected),
          throwsA(isA<OidcCancelled>().having((e) => e.reason, 'reason', missingStateReason)),
        );
      }
    });
  });

  group('WebViewOidcBrowserFlow', () {
    late GlobalKey<NavigatorState> key;
    late List<Uri> opened;
    late Uri? Function() reply;
    late int cleared;
    late int storageCleared;

    WebViewOidcBrowserFlow flow({Future<void> Function()? clearCookies, Future<void> Function()? clearStorage}) => WebViewOidcBrowserFlow(
      navigatorKey: key,
      returnUrls: [mobileReturnUrl, returnUrl],
      page: (url, matcher) {
        opened.add(url);
        return _FakePage(reply);
      },
      clearCookies: clearCookies ?? () async => cleared++,
      clearStorage: clearStorage ?? () async => storageCleared++,
    );

    setUp(() {
      key = GlobalKey<NavigatorState>();
      opened = [];
      reply = () => null;
      cleared = 0;
      storageCleared = 0;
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

    testWidgets('yetkilendirme adresinde state yoksa pencere açılmaz', (tester) async {
      await pumpApp(tester);
      await expectLater(
        flow().authorize(Uri.parse('https://hesap.test/connect/authorize?client_id=gk')),
        throwsA(isA<OidcCancelled>().having((e) => e.reason, 'reason', missingStateReason)),
      );
      await expectLater(flow().authorize(authorizeUrl('')), throwsA(isA<OidcCancelled>()));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      // Reddedilen tur pencereyi meşgul bırakmaz.
      reply = () => back(returnUrl, {'code': 'k1', 'state': 's1'});
      final f = flow();
      final ok = f.authorize(authorizeUrl('s1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('dön'));
      await tester.pumpAndSettle();
      expect((await ok).code, 'k1');
    });

    test('gezgin hazır değilse OidcCancelled', () async {
      await expectLater(flow().authorize(authorizeUrl('s1')), throwsA(isA<OidcCancelled>()));
    });

    test('çıkış pencerenin çerezlerini, yerel deposunu ve önbelleğini siler; biri silinemezse öteki yine silinir', () async {
      await flow().signOut();
      expect((cleared, storageCleared), (1, 1));
      await flow(clearCookies: () async => throw StateError('çerez deposu')).signOut();
      expect(storageCleared, 2);
      await flow(clearStorage: () async => throw StateError('depo')).signOut();
      expect(cleared, 2);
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
