import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/application_parts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Başvurularım rozeti: ödeme bekleyen kayıtta kalan süre saniyeli sayaçtır (5 dk → "1 sa" yazmaz).
void main() {
  final start = DateTime.utc(2026, 12, 18, 9);
  late DateTime now;

  Future<void> pump(WidgetTester tester, Application app) => tester.pumpWidget(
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
          home: Scaffold(body: Center(child: ApplicationStatusBadge(app: app, now: () => now))),
        ),
      );

  Application pending(Duration left) =>
      Application(id: 'a1', title: 'Yüzme', status: ApplicationStatus.pendingPayment, paymentDueAt: start.add(left));

  setUp(() => now = start);

  testWidgets('5 dakikalık süre dakika:saniye sayılır, saate yuvarlanmaz', (tester) async {
    await pump(tester, pending(const Duration(minutes: 5)));
    expect(find.text('Ödeme bekliyor · 5:00 kaldı'), findsOneWidget);
    expect(find.textContaining('sa'), findsNothing);

    now = start.add(const Duration(minutes: 1, seconds: 48));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ödeme bekliyor · 3:12 kaldı'), findsOneWidget);
  });

  testWidgets('süre dolunca sayaç kalkar', (tester) async {
    await pump(tester, pending(const Duration(seconds: 2)));
    now = start.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ödeme bekliyor'), findsOneWidget);
  });

  testWidgets('uzun süre saat:dakika:saniye', (tester) async {
    await pump(tester, pending(const Duration(hours: 22, minutes: 10)));
    expect(find.text('Ödeme bekliyor · 22:10:00 kaldı'), findsOneWidget);
  });
}
