import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/gift_market_flag.dart';
import 'package:bbb_genclik_kulubu_app/core/router/main_shell.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uygulamada "Yakında" yazmaz (11 Ara 2026): canlıda karşılığı olmayan bölüm çizilmez, yolu Keşfet'e döner.
void main() {
  late ApiBackend backend;
  setUp(() => backend = ApiConfig.backend);
  tearDown(() {
    ApiConfig.backend = backend;
    GiftMarketFlag.enabled.value = false;
  });

  test('kısayol: karşılığı olmayan ekran gizlenir, canlı ekran kalır', () {
    ApiConfig.backend = ApiBackend.live;
    expect(isHiddenRoute(Routes.games), isFalse, reason: 'Oyunlar cihazda oynanır (7 Ara 2026)');
    expect(isHiddenRoute(Routes.story('firsat-o1')), isFalse, reason: 'hikâyeler canlı içerikten');
    expect(isHiddenRoute(Routes.events), isFalse);
    expect(isHiddenRoute(Routes.opportunity('o1')), isFalse, reason: 'Fırsatlar canlıya bağlı');
    expect(isHiddenRoute(Routes.market), isTrue, reason: 'hediye pazarı kapalı');
    expect(isHiddenRoute(Routes.myGifts), isTrue);
    GiftMarketFlag.enabled.value = true;
    expect(isHiddenRoute(Routes.market), isFalse);
    ApiConfig.backend = ApiBackend.mock;
    GiftMarketFlag.enabled.value = false;
    expect(isHiddenRoute(Routes.market), isFalse, reason: 'mock modda her şey çizilir');
  });

  test('genel "Yakında" sayfası yok', () {
    ApiConfig.backend = ApiBackend.live;
    expect(Routes.isLiveUnavailable('/yakinda'), isFalse);
    expect(Routes.liveUnavailablePrefixes, isNot(contains('/hikaye')));
  });

  Future<List<int>> pumpTabs(WidgetTester tester) async {
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(bottomNavigationBar: AppTabBar(index: 0, onTap: taps.add)),
      ),
    );
    return taps;
  }

  testWidgets('sekmeler: Fırsatlar ve BUAN canlıya bağlı → beşi de çizilir, dal sırası korunur', (tester) async {
    for (final b in ApiBackend.values) {
      ApiConfig.backend = b;
      expect(AppTabBar.hiddenTabs, isEmpty, reason: '$b');
      final taps = await pumpTabs(tester);
      expect(find.text('Fırsatlar'), findsOneWidget);
      expect(find.text('BUAN'), findsOneWidget);
      await tester.tap(find.text('Profil'));
      expect(taps, [4]);
    }
  });
}
