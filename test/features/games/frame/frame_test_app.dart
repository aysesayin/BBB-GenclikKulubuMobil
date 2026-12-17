import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Çerçeve testlerinin uygulama sarmalayıcısı (daily_word_view_test.dart'taki gibi): tema, dil, yazı boyutu ve
/// "hareketi azalt".
Widget frameTestApp(
  Widget home, {
  Locale locale = const Locale('tr'),
  bool dark = false,
  double scale = 1,
  bool reduceMotion = false,
}) => MaterialApp(
  theme: dark ? AppTheme.dark : AppTheme.light,
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (c, child) => MediaQuery(
    data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduceMotion),
    child: child!,
  ),
  home: home,
);

/// Ekran boyutu (mantıksal px); test bitince sıfırlanır.
void setScreen(WidgetTester t, Size size) {
  t.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

/// Dar ekran + büyük yazı denemeleri: (ad, dil).
const frameLocales = [('tr', Locale('tr')), ('en', Locale('en'))];
