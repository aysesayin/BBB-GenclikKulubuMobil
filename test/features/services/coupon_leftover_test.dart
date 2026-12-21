import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/widgets/coupon_code.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kupon satırı: kullanılmayan tutarın nereye gideceği yazar; artan yoksa ya da kupon eklenmediyse not çıkmaz.
void main() {
  Future<void> pump(WidgetTester tester, {String? code = 'GENC50', num leftover = 0, bool toBalance = false}) async {
    tester.view.physicalSize = const Size(360, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: CouponCodeRow(
            code: code,
            amount: 30,
            leftover: leftover,
            leftoverToBalance: toBalance,
            onAdd: () {},
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('artan bakiyeye geçiyorsa bunu yazar', (tester) async {
    await pump(tester, leftover: 20, toBalance: true);
    expect(find.textContaining('bakiyene eklenecek'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('artan bakiyeye geçmiyorsa kuponda kalacağını yazar', (tester) async {
    await pump(tester, leftover: 20);
    expect(find.textContaining('kuponunda kalır'), findsOneWidget);
    expect(find.textContaining('bakiyene eklenecek'), findsNothing);
  });

  testWidgets('artan yoksa ya da kupon eklenmediyse not yok', (tester) async {
    await pump(tester);
    expect(find.textContaining('Kalan'), findsNothing);
    await pump(tester, code: null, leftover: 20, toBalance: true);
    expect(find.textContaining('Kalan'), findsNothing);
  });
}
