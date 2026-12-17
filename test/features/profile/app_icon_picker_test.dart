import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_icon_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/widgets/app_icon_picker.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_icon_controller_test.dart' show FakeAppIconPlatform;

/// Ayarlar › Görünüm › Uygulama ikonu: Otomatik panelin ikonunu gösterir; seçim telefona bildirilir ve kalıcıdır.
void main() {
  late CacheStore cache;
  late FakeAppIconPlatform platform;
  late AppIconController icons;
  late UiPrefsController prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    platform = FakeAppIconPlatform();
    icons = AppIconController(cache, platform: platform, fetchSite: () async => AppIconChoice.winter);
    prefs = UiPrefsController(cache);
  });

  Future<void> pump(WidgetTester tester, {TargetPlatform os = TargetPlatform.android}) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppIconController>.value(value: icons),
          ChangeNotifierProvider<UiPrefsController>.value(value: prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light.copyWith(platform: os),
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: AppIconPicker())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Otomatik → panelin ikonu; dönem ikonu seçilir, Otomatik geri getirir', (tester) async {
    await icons.refreshSite();
    await pump(tester);
    expect(find.text('Uygulama ikonu'), findsOneWidget);
    expect(
      find.text("Gençlik Kulübü'nün seçtiği ikonu kullanır (şu an: Kış). İkon, uygulamadan çıkınca değişir."),
      findsOneWidget,
    );
    expect(tester.getSemantics(find.bySemanticsLabel('Otomatik')), containsSemantics(isSelected: true));

    await tester.tap(find.bySemanticsLabel('Milli günler'));
    await tester.pumpAndSettle();
    expect(icons.choice, AppIconChoice.national);
    expect(platform.applied.last, AppIconChoice.national);
    expect(find.textContaining('Milli günler: yalnız bu telefonda geçerli.'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Milli günler')), containsSemantics(isSelected: true));
    expect(AppIconController(cache).choice, AppIconChoice.national, reason: 'kalıcı');

    await tester.tap(find.bySemanticsLabel('Otomatik'));
    await tester.pumpAndSettle();
    expect(icons.choice, isNull);
    expect(platform.applied.last, AppIconChoice.winter);
  });

  testWidgets("iPhone'da çıkınca değişir notu yok", (tester) async {
    await pump(tester, os: TargetPlatform.iOS);
    expect(find.text("Gençlik Kulübü'nün seçtiği ikonu kullanır (şu an: Normal)."), findsOneWidget);
  });

  testWidgets('Kolay Mod, dar ekran: taşmadan alt satıra geçer', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await prefs.setEasyMode(true);
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.bySemanticsLabel('Kutlama')).width, greaterThanOrEqualTo(56), reason: 'Kolay Mod dokunma hedefi');
  });

  testWidgets('ikon değiştiremeyen ortamda ya da denetleyici yoksa çizilmez', (tester) async {
    icons = AppIconController(cache, platform: FakeAppIconPlatform(isSupported: false));
    await pump(tester);
    expect(find.byType(Wrap), findsNothing);

    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppIconPicker())));
    expect(find.byType(Wrap), findsNothing);
  });
}
