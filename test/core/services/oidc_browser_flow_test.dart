import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/services/oidc_browser_flow.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bursa Hesabı dönüşü: giriş ekranı beklerken, beklemesi bittikten sonra ve uygulama kapanıp dönüş
/// bağlantısıyla yeniden açıldığında.
void main() {
  final returnUrl = Uri.parse('https://genclik.test/giris/donus');
  final mobileReturnUrl = Uri.parse('https://genclik.test/uygulama/giris-donus');
  Uri authorizeUrl(String state) => Uri.parse('https://hesap.test/connect/authorize?client_id=gk&state=$state');
  Uri back(String state, {String code = 'kod'}) => returnUrl.replace(queryParameters: {'code': code, 'state': state});
  const short = Duration(milliseconds: 10);

  late CacheStore cache;
  late DateTime now;
  late List<Uri> launched;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    now = DateTime(2026, 12, 3, 10);
    launched = [];
  });

  AppLinksOidcBrowserFlow flow(StreamController<Uri> links) => AppLinksOidcBrowserFlow(
    cache: cache,
    returnUrls: [mobileReturnUrl, returnUrl],
    links: links.stream,
    launch: (url) async {
      launched.add(url);
      return true;
    },
    clock: () => now,
  );

  test('beklenen dönüş turu tamamlar; aynı bağlantı yeniden gelirse yok sayılır', () async {
    final links = StreamController<Uri>();
    final f = flow(links);
    final late = <OidcReturn>[];
    f.lateReturns.listen(late.add);

    final pending = f.authorize(authorizeUrl('s1'));
    await pumpEventQueue();
    expect(launched.single.queryParameters['state'], 's1');
    links.add(back('s1', code: 'k1'));
    final r = await pending;
    expect((r.code, r.state), ('k1', 's1'));

    links.add(back('s1', code: 'k1'));
    await pumpEventQueue();
    expect(late, isEmpty);
  });

  test('mobil kanal dönüşü (/uygulama/giris-donus) turu tamamlar', () async {
    final links = StreamController<Uri>();
    final f = flow(links);
    final pending = f.authorize(authorizeUrl('m1'));
    await pumpEventQueue();
    links.add(mobileReturnUrl.replace(queryParameters: {'code': 'km', 'state': 'm1'}));
    final r = await pending;
    expect((r.code, r.state), ('km', 'm1'));
  });

  test('tanınmayan state ya da başka bir dönüş adresi bekleyen turu bitirmez', () async {
    final links = StreamController<Uri>();
    final f = flow(links);
    final pending = f.authorize(authorizeUrl('s1'));
    await pumpEventQueue();
    links
      ..add(back('yabanci', code: 'kx'))
      ..add(Uri.parse('https://genclik.test/odeme/donus?code=kp&state=s1'))
      ..add(back('s1', code: 'k1'));
    expect((await pending).code, 'k1');
  });

  test('bekleme süresi dolduktan sonra biten kayıt: dönüş geç dönüşlere düşer', () async {
    final links = StreamController<Uri>();
    final f = flow(links);
    final late = <OidcReturn>[];
    f.lateReturns.listen(late.add);

    await expectLater(f.authorize(authorizeUrl('s1'), timeout: short), throwsA(isA<OidcCancelled>()));
    links.add(back('s1', code: 'k2'));
    await pumpEventQueue();
    expect(late.single.code, 'k2');
    expect(late.single.state, 's1');
  });

  test('uygulama kapanıp dönüş bağlantısıyla açılınca kaydedilen state tanınır', () async {
    await expectLater(flow(StreamController<Uri>()).authorize(authorizeUrl('s1'), timeout: short), throwsA(isA<OidcCancelled>()));

    // Yeni süreç: app_links uygulamayı açan bağlantıyı ilk dinleyiciye verir.
    final cold = StreamController<Uri>()..add(back('s1', code: 'k3'));
    final f = flow(cold);
    final late = <OidcReturn>[];
    f.lateReturns.listen(late.add);
    f.start();
    await pumpEventQueue();
    expect(late.single.code, 'k3');
  });

  test('ömrü dolmuş ya da hiç başlatılmamış state ile gelen dönüş oturum açtırmaz', () async {
    final links = StreamController<Uri>();
    final f = flow(links);
    final late = <OidcReturn>[];
    f.lateReturns.listen(late.add);

    await expectLater(f.authorize(authorizeUrl('s1'), timeout: short), throwsA(isA<OidcCancelled>()));
    now = now.add(AppLinksOidcBrowserFlow.pendingLifetime + const Duration(minutes: 1));
    links
      ..add(back('s1'))
      ..add(back('hic-baslatilmadi'));
    await pumpEventQueue();
    expect(late, isEmpty);
  });

  test('merkezden hata dönerse bekleyen tur OidcCancelled ile biter', () async {
    final links = StreamController<Uri>();
    final f = flow(links);
    final pending = f.authorize(authorizeUrl('s1'));
    await pumpEventQueue();
    links.add(returnUrl.replace(queryParameters: {'error': 'access_denied', 'state': 's1'}));
    await expectLater(pending, throwsA(isA<OidcCancelled>()));
  });
}
