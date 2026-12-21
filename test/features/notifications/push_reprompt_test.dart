import 'package:bbb_genclik_kulubu_app/core/services/push/push_service.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/features/notifications/push_reprompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../events/discover_test_app.dart';

class _FakePush implements PushService {
  _FakePush(this.state, {this.grant = true, this.onRequest});

  PushPermission state;
  int requests = 0;

  /// requestPermission'ın sonucu.
  final bool grant;

  /// İstek sırasında (ör. sistem isteminin uygulamayı `inactive` yapması).
  final void Function()? onRequest;

  @override
  bool get available => true;

  @override
  Future<PushPermission> permission() async => state;

  @override
  Future<bool> requestPermission() async {
    requests++;
    onRequest?.call();
    return grant;
  }

  @override
  Future<void> start() async {}

  @override
  Future<String?> takeLaunchRoute() async => null;

  @override
  Future<void> reRegister({String? refreshToken}) async {}
}

void main() {
  late CacheStore cache;
  var settingsOpened = 0;

  /// Soruyu başlatır ve alt sayfanın açılmasını bekler; dönen kayıttaki gelecek soru bitince tamamlanır.
  Future<(Future<void>,)> ask(WidgetTester tester, _FakePush push) async {
    final screen = tester.element(find.byType(Scaffold));
    final f = PushReprompt.afterApplication(
      push: push,
      cache: cache,
      context: () => screen,
      openSettings: () async => settingsOpened++,
      delay: Duration.zero,
    );
    await tester.pumpAndSettle();
    return (f,);
  }

  Future<void> open(WidgetTester tester) async {
    await pumpDiscoverScreen(tester, const Scaffold(body: SizedBox.expand()));
    cache = CacheStore(await SharedPreferences.getInstance());
    settingsOpened = 0;
  }

  testWidgets('izin yok: sorulur, "Bildirimlere izin ver" sistem istemini açar; ikinci başvuruda sorulmaz', (tester) async {
    await open(tester);
    final push = _FakePush(PushPermission.askable);

    final (f,) = await ask(tester, push);
    expect(find.text('Başvurunla ilgili haberleri kaçırma'), findsOneWidget);
    await tester.tap(find.text('Bildirimlere izin ver'));
    await tester.pumpAndSettle();
    await f;
    expect(push.requests, 1);

    await (await ask(tester, push)).$1;
    expect(find.text('Başvurunla ilgili haberleri kaçırma'), findsNothing);
    expect(push.requests, 1);
  });

  testWidgets('"Şimdi değil": istem açılmaz, bir daha da sorulmaz', (tester) async {
    await open(tester);
    final push = _FakePush(PushPermission.askable);

    final (f,) = await ask(tester, push);
    await tester.tap(find.text('Şimdi değil'));
    await tester.pumpAndSettle();
    await f;
    expect(push.requests, 0);
    expect(cache.readBool(PushReprompt.shownKey), isTrue);
  });

  testWidgets('izin verilmişse hiç gösterilmez ve hak harcanmaz', (tester) async {
    await open(tester);
    final push = _FakePush(PushPermission.granted);

    await (await ask(tester, push)).$1;
    expect(find.text('Başvurunla ilgili haberleri kaçırma'), findsNothing);
    expect(cache.readBool(PushReprompt.shownKey), isNull);
  });

  testWidgets('istem hiç açılmadan red (Android kalıcı ret / 12 ve öncesi): "İzin ver" Ayarlar\'ı açar', (tester) async {
    await open(tester);
    final push = _FakePush(PushPermission.askable, grant: false);

    final (f,) = await ask(tester, push);
    await tester.tap(find.text('Bildirimlere izin ver'));
    await tester.pumpAndSettle();
    await f;
    expect(push.requests, 1);
    expect(settingsOpened, 1);
  });

  testWidgets('sistem istemi göründü ve reddedildi: Ayarlar açılmaz', (tester) async {
    await open(tester);
    final binding = tester.binding;
    final push = _FakePush(
      PushPermission.askable,
      grant: false,
      onRequest: () {
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      },
    );

    final (f,) = await ask(tester, push);
    await tester.tap(find.text('Bildirimlere izin ver'));
    await tester.pumpAndSettle();
    await f;
    expect(push.requests, 1);
    expect(settingsOpened, 0);
  });

  testWidgets('iOS\'ta reddedilmişse düğme Ayarlar\'ı açar', (tester) async {
    await open(tester);
    final push = _FakePush(PushPermission.blocked);

    final (f,) = await ask(tester, push);
    expect(find.textContaining("Ayarlar'da Bildirimler'i"), findsOneWidget);
    await tester.tap(find.text('Ayarları aç'));
    await tester.pumpAndSettle();
    await f;
    expect(settingsOpened, 1);
    expect(push.requests, 0);
  });
}
