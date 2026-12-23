import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/profile_stats.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/widgets/profile_stats_row.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Canlı profil: sayaçlar canlı veriyle; ilçe sırası okunamazsa karo çizilmez, sahte sıra ve "Yakında" yok
/// (11 Ara 2026).
void main() {
  Widget app(Widget child) => MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: ListView(children: [child])),
      );

  testWidgets('sıra yoksa karo çizilmez; varsa sayı ve dokununca lig', (tester) async {
    var opened = 0;
    const stats = ProfileStats(totalBuanEarned: 350, eventsAttended: 3, opportunitiesUsed: 2);
    await tester.pumpWidget(app(ProfileStatsRow(stats: stats, onRank: () => opened++)));
    await tester.pumpAndSettle();
    expect(find.text('İlçe sıralaman'), findsNothing, reason: 'sıra 0 → karo yok');
    expect(find.text('350'), findsOneWidget);
    expect(find.textContaining('akında'), findsNothing);

    await tester.pumpWidget(app(ProfileStatsRow(stats: stats.copyWith(districtRank: 12, rankLive: true), onRank: () => opened++)));
    await tester.pumpAndSettle();
    expect(find.text('İlçe sıralaman'), findsOneWidget);
    await tester.tap(find.text('İlçe sıralaman'));
    expect(opened, 1);
  });

  testWidgets('BUAN, etkinlik ve fırsat karoları kendi ekranını açar; geri çağrısı yoksa dokunulmaz', (tester) async {
    final opened = <String>[];
    const stats = ProfileStats(totalBuanEarned: 350, eventsAttended: 3, opportunitiesUsed: 2);
    await tester.pumpWidget(app(ProfileStatsRow(
      stats: stats,
      onBuan: () => opened.add('buan'),
      onEvents: () => opened.add('events'),
      onOpportunities: () => opened.add('opportunities'),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toplam kazanılan BUAN'));
    await tester.tap(find.text('Katıldığın etkinlik'));
    await tester.tap(find.text('Kullandığın fırsat'));
    expect(opened, ['buan', 'events', 'opportunities']);

    await tester.pumpWidget(app(ProfileStatsRow(stats: stats, onBuan: () => opened.add('buan'))));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('Kullandığın fırsat')).flagsCollection.isButton, isFalse);
    await tester.tap(find.text('Kullandığın fırsat'), warnIfMissed: false);
    expect(opened, hasLength(3), reason: 'çocukta kapalı ekranın karosu dokunulmaz');
  });
}
