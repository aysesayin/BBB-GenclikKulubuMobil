import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/widgets/steps_week_chart.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.light,
  locale: const Locale('tr'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: child)),
);

/// "Bu hafta" kartı: canlıda geçmiş günler gelmiyorken aynı kart "Yakında"; sayı uydurulmaz.
void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  testWidgets('veri varken hedef gün sayısı yazılır', (tester) async {
    await tester.pumpWidget(
      _app(
        StepsWeekChart(
          days: [(DateTime(2026, 10, 15), 9000), (DateTime(2026, 10, 16), 6240)],
          goal: 8000,
          goalDays: 1,
          targetDays: 6,
        ),
      ),
    );
    expect(find.text('Bu hafta'), findsOneWidget);
    expect(find.text('1 / 6 gün hedefte'), findsOneWidget);
    expect(find.text('Yakında'), findsNothing);
  });
}
