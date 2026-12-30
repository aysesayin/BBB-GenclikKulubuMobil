import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_day_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Oyunlar sayfasının günlük özeti: sayaç, toplanan puan, hepsi alınınca kutlama, misafirde giriş çağrısı; altı dilde ve
/// büyük yazıda taşma yok.
void main() {
  const some = (earned: 4, total: 13, points: 20, maxPoints: 65);
  const all = (earned: 13, total: 13, points: 65, maxPoints: 65);

  Future<AppLocalizations> pump(
    WidgetTester t,
    GameDayTotals totals, {
    VoidCallback? onSignIn,
    String locale = 'tr',
    double scale = 1,
    double width = 320,
    bool dark = false,
  }) async {
    t.view
      ..physicalSize = Size(width, 1400) * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [GameDayCard(totals: totals, onSignIn: onSignIn)],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return lookupAppLocalizations(Locale(locale));
  }

  testWidgets('sayaç, puan ve ilerleme çubuğu; kuralın cümlesi', (t) async {
    final l = await pump(t, some);
    expect(find.text(l.gameDayTitle), findsOneWidget);
    expect(find.text(l.gameDayProgress(4, 13)), findsOneWidget);
    expect(find.text('20/65 BUAN'), findsOneWidget);
    expect(find.text(l.gameDayHint), findsOneWidget);
    expect(t.widget<AppProgressBar>(find.byType(AppProgressBar)).value, closeTo(4 / 13, .001));
    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('hepsi alınınca kutlama metni', (t) async {
    final l = await pump(t, all);
    expect(find.text(l.gameDayAllTitle), findsOneWidget);
    expect(find.text(l.gameDayAllBody), findsOneWidget);
    expect(find.text(l.gameDayHint), findsNothing);
  });

  testWidgets('misafir: sayaç yok, bugün alınabilecek puan ve giriş düğmesi', (t) async {
    var taps = 0;
    final l = await pump(t, (earned: 0, total: 13, points: 0, maxPoints: 65), onSignIn: () => taps++);
    expect(find.text(l.gameDaySignIn(65)), findsOneWidget);
    expect(find.byType(AppProgressBar), findsNothing);
    await t.tap(find.text(l.guestLogin));
    expect(taps, 1);
  });

  for (final locale in ['tr', 'en', 'ar', 'de', 'ru', 'zh']) {
    testWidgets('320 px, $locale: normal ve iki kat yazıda taşma yok', (t) async {
      for (final (totals, guest) in [(some, false), (all, false), (some, true)]) {
        for (final scale in [1.0, 2.0]) {
          await pump(t, totals, onSignIn: guest ? () {} : null, locale: locale, scale: scale, dark: scale == 2);
          expect(t.takeException(), isNull);
        }
      }
    });
  }
}
