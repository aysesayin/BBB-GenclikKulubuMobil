import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/brand_colors.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_color_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/widgets/theme_color_picker.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ayarlar › Görünüm › Tema rengi: seçim bütün temayı (GenclikApp gibi kökten) değiştirir ve cihazda kalır.
void main() {
  late CacheStore cache;
  late ThemeColorController colors;
  late UiPrefsController prefs;
  AppPalette? shown;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    colors = ThemeColorController(cache, fetchSite: () async => BrandColors(primary: const Color(0xFF1E3A8A)));
    prefs = UiPrefsController(cache);
    shown = null;
  });

  Future<void> pump(WidgetTester tester, {ThemeMode mode = ThemeMode.light}) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeColorController>.value(value: colors),
          ChangeNotifierProvider<UiPrefsController>.value(value: prefs),
        ],
        // GenclikApp ile aynı: tema kökte renklerden kurulur.
        child: Selector<ThemeColorController, BrandColors>(
          selector: (_, c) => c.colors,
          builder: (context, brand, _) => MaterialApp(
            theme: AppTheme.lightFor(brand),
            darkTheme: AppTheme.darkFor(brand),
            themeMode: mode,
            locale: const Locale('tr'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  shown = context.palette;
                  return const Padding(padding: EdgeInsets.all(16), child: ThemeColorPicker());
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Otomatik → sitedeki renk; hazır renk seçilince ekranlar o renge geçer, Otomatik geri getirir', (tester) async {
    await colors.refreshSite();
    await pump(tester);
    expect(find.text('Tema rengi'), findsOneWidget);
    expect(find.text('Gençlik Kulübü web sitesindeki rengi kullanır.'), findsOneWidget);
    expect(shown!.teal, const Color(0xFF1E3A8A), reason: 'panelin ana rengi');
    expect(tester.getSemantics(find.bySemanticsLabel('Otomatik')), containsSemantics(isSelected: true));

    await tester.tap(find.bySemanticsLabel('Mavi'));
    await tester.pumpAndSettle();
    expect(colors.choice, ThemeColorChoice.blue);
    expect(shown!.primary, ThemeColorChoice.blue.color);
    expect(Theme.of(tester.element(find.byType(ThemeColorPicker))).colorScheme.primary, shown!.teal);
    expect(find.text('Mavi: yalnız bu telefonda geçerli.'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Mavi')), containsSemantics(isSelected: true));
    expect(ThemeColorController(cache).choice, ThemeColorChoice.blue, reason: 'kalıcı');

    await tester.tap(find.bySemanticsLabel('Otomatik'));
    await tester.pumpAndSettle();
    expect(colors.choice, isNull);
    expect(shown!.teal, const Color(0xFF1E3A8A));
  });

  testWidgets('koyu tema ve Kolay Mod: büyük örnekler dar ekranda taşmadan alt satıra geçer', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await prefs.setEasyMode(true);
    await colors.setChoice(ThemeColorChoice.pink);
    await pump(tester, mode: ThemeMode.dark);
    expect(tester.takeException(), isNull);
    expect(shown!.isDark, isTrue);
    expect(shown!.primary, BrandColors(primary: ThemeColorChoice.pink.color).applyTo(AppPalette.dark).primary);
    expect(tester.getSize(find.bySemanticsLabel('Yeşil')).width, greaterThanOrEqualTo(56), reason: 'Kolay Mod dokunma hedefi');
  });

  testWidgets('denetleyici verilmemişse (ekran testleri) seçici çizilmez', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ThemeColorPicker())));
    expect(find.byType(Wrap), findsNothing);
  });
}
