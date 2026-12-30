import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/league_widgets.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lig satırı (`GET buan/lig` `gorselAdresi`, değişiklik defteri 2026-12-30): görsel doluysa çizilir, boşsa ya da
/// yüklenemezse baş harfler.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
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
        home: Scaffold(body: Center(child: child)),
      ),
    );
    await tester.pump();
  }

  const base = BuanLeagueEntry(
    rank: 4,
    userId: 'sira-4',
    name: 'Ece K.',
    initials: 'EK',
    points: 120,
  );

  testWidgets('görsel yoksa baş harfler', (tester) async {
    await pump(tester, const LeagueRow(entry: base));
    expect(find.text('EK'), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });

  testWidgets(
    'görsel doluysa çizilir; yüklenirken ve yüklenemezse baş harfler',
    (tester) async {
      const url = 'https://hesap.test/api/v1/avatarlar/a.webp';
      await pump(tester, LeagueRow(entry: base.copyWith(avatarUrl: url)));
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, url);
      expect(find.text('EK'), findsOneWidget);
      final context = tester.element(find.byType(CachedNetworkImage));
      await pump(tester, image.errorWidget!(context, url, Exception('404')));
      expect(find.text('EK'), findsOneWidget);
    },
  );
}
