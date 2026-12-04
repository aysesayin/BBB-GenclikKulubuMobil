import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/waitlist_offer_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 2, 8);

  Future<(int, int)> pump(WidgetTester tester, Duration left) async {
    var accepted = 0, rejected = 0;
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
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: WaitlistOfferCard(
              offer: WaitlistOffer(id: 't1', applicationId: 'a1', title: 'Yüzme Kursu', place: 'Fethiye Havuzu', group: 'Sabah', deadline: now.add(left)),
              now: now,
              busy: false,
              onAccept: () => accepted++,
              onReject: () => rejected++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Kabul et'));
    await tester.tap(find.text('Reddet'));
    return (accepted, rejected);
  }

  testWidgets('kalan süre ve düğmeler', (tester) async {
    expect(await pump(tester, const Duration(hours: 5, minutes: 12)), (1, 1));
    expect(find.text('5 sa 12 dk içinde yanıtla'), findsOneWidget);
    expect(find.text('Fethiye Havuzu · Sabah'), findsOneWidget);

    await pump(tester, const Duration(minutes: 42));
    expect(find.text('42 dk içinde yanıtla'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
