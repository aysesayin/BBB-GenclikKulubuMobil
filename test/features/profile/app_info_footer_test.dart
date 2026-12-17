import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/widgets/app_info_footer.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSession extends SessionController {
  _FakeSession(CacheStore cache, {required this.guest}) : super(secure: SecureStorage(), cache: cache);
  final bool guest;
  @override
  bool get isGuest => guest;
}

void main() {
  late CacheStore cache;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'x', packageName: 'x', version: '1.0.0', buildNumber: '2', buildSignature: '');
    cache = await CacheStore.create();
  });

  Future<void> pump(WidgetTester tester, {required bool guest}) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: _FakeSession(cache, guest: guest)),
          ChangeNotifierProvider<UiPrefsController>(create: (_) => UiPrefsController(cache)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: SingleChildScrollView(child: AppInfoFooter())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sürüm, yayın tarihi ve erişilebilirlik satırı görünür', (tester) async {
    await pump(tester, guest: false);
    expect(find.text('Sürüm 1.0.0 (2)'), findsOneWidget);
    expect(find.text('Yayın tarihi: 17 Aralık 2026'), findsOneWidget);
    expect(find.text('Erişilebilirlik'), findsOneWidget);
    expect(find.text("WCAG 2.2 AA'ya uygun"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('satıra dokununca WCAG 2.2 AA bildirimi açılır; üyede Destek düğmesi var', (tester) async {
    await pump(tester, guest: false);
    await tester.tap(find.text('Erişilebilirlik'));
    await tester.pumpAndSettle();
    expect(find.text('WCAG 2.2 AA'), findsOneWidget);
    expect(find.text('Son değerlendirme: 16 Aralık 2026'), findsOneWidget);
    expect(find.text("Destek'e yaz"), findsOneWidget);
    await tester.ensureVisible(find.text('Kapat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
    expect(find.text('WCAG 2.2 AA'), findsNothing);
  });

  testWidgets('misafirde bildirim açılır, Destek düğmesi yok', (tester) async {
    await pump(tester, guest: true);
    await tester.tap(find.text('Erişilebilirlik'));
    await tester.pumpAndSettle();
    expect(find.text('WCAG 2.2 AA'), findsOneWidget);
    expect(find.text("Destek'e yaz"), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
