import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/router/main_shell.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// `YAKINDA=false` (mağaza derlemesi): canlıda karşılığı olmayan bölümlerin yer tutucuları gizlenir.
void main() {
  late ApiBackend backend;
  late bool show;
  setUp(() {
    backend = ApiConfig.backend;
    show = ApiConfig.showComingSoon;
  });
  tearDown(() {
    ApiConfig.backend = backend;
    ApiConfig.showComingSoon = show;
  });

  test('yalnız canlıda ve ayar kapalıyken gizlenir; varsayılan gizle (3 Ara 2026)', () {
    expect(const bool.fromEnvironment('YAKINDA'), isFalse);
    expect(show, isFalse, reason: 'ApiConfig.showComingSoon varsayılanı');
    ApiConfig.backend = ApiBackend.mock;
    ApiConfig.showComingSoon = false;
    expect(ApiConfig.hideComingSoon, isFalse);
    ApiConfig.backend = ApiBackend.live;
    expect(ApiConfig.hideComingSoon, isTrue);
    ApiConfig.showComingSoon = true;
    expect(ApiConfig.hideComingSoon, isFalse);
  });

  test('kısayol: karşılığı olmayan ekran gizlenir, canlı ekran kalır', () {
    ApiConfig.backend = ApiBackend.live;
    ApiConfig.showComingSoon = false;
    expect(isHiddenRoute(Routes.games), isFalse, reason: 'Oyunlar cihazda oynanır (7 Ara 2026)');
    expect(isHiddenRoute('/hikaye/s1'), isTrue, reason: 'Hikâye ucu yok');
    expect(isHiddenRoute(Routes.events), isFalse);
    expect(isHiddenRoute(Routes.opportunity('o1')), isFalse, reason: 'Fırsatlar canlıya bağlı');
    expect(isHiddenRoute(Routes.market), isTrue, reason: 'BU\'AN Pazar ucu yok');
    ApiConfig.showComingSoon = true;
    expect(isHiddenRoute('/hikaye/s1'), isFalse);
    expect(isSoonRoute('/hikaye/s1'), isTrue);
    expect(isSoonRoute(Routes.games), isFalse);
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

  testWidgets('sekmeler: Fırsatlar ve BUAN canlıya bağlı → YAKINDA kapalıyken (varsayılan) de beşi, dal sırası korunur', (tester) async {
    ApiConfig.backend = ApiBackend.live;
    ApiConfig.showComingSoon = true;
    await pumpTabs(tester);
    expect(find.text('Fırsatlar'), findsOneWidget);
    expect(find.text('BUAN'), findsOneWidget);

    ApiConfig.showComingSoon = false;
    expect(AppTabBar.hiddenWhenSoonHidden, isEmpty);
    final taps = await pumpTabs(tester);
    expect(find.text('Fırsatlar'), findsOneWidget);
    expect(find.text('BUAN'), findsOneWidget);
    await tester.tap(find.text('Profil'));
    expect(taps, [4]);
  });
}
