import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/opportunities/test_app.dart';

class _MockSecure extends Mock implements SecureStorage {}

/// Misafir; [become] ile girişi taklit eder (güvenli depoya yazmadan).
class _Session extends SessionController {
  _Session(CacheStore cache) : super(secure: _MockSecure(), cache: cache);

  bool _member = false;

  @override
  bool get isAuthenticated => _member;

  @override
  bool get isGuest => !_member;

  void become() {
    _member = true;
    notifyListeners();
  }
}

/// Giriş yapmadan açılan, oturum isteyen sayfa (ör. BU'AN Lig, Rozetler, Bildirimler) "Bir şeyler ters gitti" değil,
/// giriş çağrısı gösterir; girişten sonra kendiliğinden yeniden yüklenir.
void main() {
  Future<_Session> session() async {
    SharedPreferences.setMockInitialValues({});
    return _Session(await CacheStore.create());
  }

  List<RouteBase> routes(Future<void> Function() onRetry) => [
    GoRoute(
      path: '/sayfa',
      builder: (_, _) => Scaffold(body: ErrorStateView(error: const UnauthorizedException(), onRetry: onRetry)),
    ),
    GoRoute(path: Routes.login, builder: (_, s) => Scaffold(body: Text('from=${s.uri.queryParameters['from']}'))),
  ];

  testWidgets('hata yerine giriş çağrısı; düğme girişe bulunduğu sayfayla gider', (tester) async {
    await pumpTestApp(tester, session: await session(), initial: '/sayfa', routes: routes(() async {}));

    expect(find.text('Önce giriş yap'), findsOneWidget);
    expect(find.text('Bir şeyler ters gitti'), findsNothing);
    expect(find.text('Tekrar dene'), findsNothing);

    await tester.tap(find.text('Giriş yap / Üye ol'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('from=/sayfa'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('giriş yapılınca sayfa kendiliğinden yeniden yüklenir', (tester) async {
    var retries = 0;
    final s = await session();
    await pumpTestApp(tester, session: s, initial: '/sayfa', routes: routes(() async => retries++));
    expect(retries, 0);

    s.become();
    await tester.pump();
    expect(retries, 1);
    await disposeApp(tester);
  });
}
