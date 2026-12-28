import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/payment_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'discover_test_app.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    VoidCallback? onAction,
    Size size = const Size(393, 852),
    bool dark = false,
    PaymentNoticeTone tone = PaymentNoticeTone.waiting,
  }) async {
    await pumpDiscoverScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => tone == PaymentNoticeTone.success
                  ? PaymentNotice.show(
                      context,
                      tone: tone,
                      title: 'Ödeme tamamlandı',
                      body: 'Aidat ödemen alındı. Ela için seçilen aylar ödendi.',
                    )
                  : PaymentNotice.show(
                      context,
                      tone: tone,
                      title: 'Ödemen tamamlanmadı',
                      body: 'Yerin senin için ayrıldı. Saat 15:05 olmadan ödemezsen başvurun iptal olur.',
                      detail: 'POS yanıt vermedi',
                      actionLabel: 'Ödemeye git',
                      onAction: onAction,
                    ),
              child: const Text('göster'),
            ),
          ),
        ),
      ),
      size: size,
      dark: dark,
    );
    await tester.tap(find.text('göster'));
    await tester.pumpAndSettle();
  }

  testWidgets('ödeme bekliyor: başlık, saatli açıklama, gerekçe ve eylem; çarpı kapatır', (tester) async {
    await open(tester, onAction: () {});
    expect(find.text('Ödemen tamamlanmadı'), findsOneWidget);
    expect(find.textContaining('Saat 15:05 olmadan'), findsOneWidget);
    expect(find.text('POS yanıt vermedi'), findsOneWidget);
    expect(find.text('Ödemeye git'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Kapat'));
    await tester.pumpAndSettle();
    expect(find.text('Ödemen tamamlanmadı'), findsNothing);
  });

  testWidgets('eylem çalışır ve bildirim kapanır', (tester) async {
    var went = 0;
    await open(tester, onAction: () => went++);
    await tester.tap(find.text('Ödemeye git'));
    await tester.pumpAndSettle();
    expect(went, 1);
    expect(find.text('Ödemen tamamlanmadı'), findsNothing);
  });

  testWidgets('eylemi olsa da süre dolunca kendiliğinden kapanır', (tester) async {
    await open(tester, onAction: () {});
    expect(find.byType(AppIconButton), findsOneWidget);
    await tester.pump(PaymentNotice.duration + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Ödemen tamamlanmadı'), findsNothing);
  });

  testWidgets('ödeme alındı: yeşil kart, başlık ve açıklama; eylem yok, çarpı kapatır', (tester) async {
    await open(tester, tone: PaymentNoticeTone.success);
    expect(find.text('Ödeme tamamlandı'), findsOneWidget);
    expect(find.textContaining('seçilen aylar ödendi'), findsOneWidget);
    expect(find.byType(AppButton), findsNothing);
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.backgroundColor, tester.element(find.byType(SnackBar)).palette.successSoft);

    await tester.tap(find.bySemanticsLabel('Kapat'));
    await tester.pumpAndSettle();
    expect(find.text('Ödeme tamamlandı'), findsNothing);
  });

  testWidgets('ödeme alındı kartı dar ekranda ve koyu temada taşmaz', (tester) async {
    await open(tester, tone: PaymentNoticeTone.success, size: const Size(320, 640), dark: true);
    expect(find.text('Ödeme tamamlandı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dar ekranda ve koyu temada taşma yok', (tester) async {
    await open(tester, onAction: () {}, size: const Size(320, 640), dark: true);
    expect(find.text('Ödemen tamamlanmadı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
