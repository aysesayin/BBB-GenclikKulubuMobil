import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/card_palette.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/widgets/summit_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kayıt sonundaki örnek kart, üyenin göreceği varsayılan kartla (Bursa yeşili) aynı renkte. Yazıların bu zeminde ve
/// parlamada ≥ 4,5:1 olduğunu `card_palette_test.dart` ölçer.
void main() {
  for (final (name, theme) in [('açık', AppTheme.light), ('koyu', AppTheme.dark)]) {
    testWidgets('$name tema: zemin, yazı ve parlama varsayılan kart paletinden', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Center(
            child: SummitCard(flip: 0, name: 'Ayşe Su', memberNo: '0016 4821', level: 'Çaylak', qrData: '', checkInCode: ''),
          ),
        ),
      );
      const k = CardPalette.bursa;
      final gradients = tester
          .widgetList<DecoratedBox>(find.descendant(of: find.byType(SummitCard), matching: find.byType(DecoratedBox)))
          .map((d) => (d.decoration as BoxDecoration).gradient)
          .nonNulls
          .toList();
      expect(gradients.first.colors, [k.start, k.end]);
      // Parlama yalnız beyaz ve ölçülen opaklığı aşmaz.
      final sheen = gradients.last.colors;
      expect(sheen.map((c) => c.withValues(alpha: 1)).toSet(), {const Color(0xFFFFFFFF)});
      expect(sheen.map((c) => c.a).reduce((a, b) => a > b ? a : b), closeTo(.28 * k.sheen, .001));
      Color? color(String text) => tester.widget<Text>(find.text(text)).style?.color;
      expect(color('Ayşe Su'), k.on);
      expect(color('Bursa Büyükşehir'), k.script);
    });
  }
}
