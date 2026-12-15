import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/secure_screen.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view/payment_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view_model/payment_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'payment_fakes.dart';

const _request = PaymentRequest(registrationId: 'k1', amount: 120, title: 'Yüzme Kursu');

void main() {
  late FakePaymentRepository repo;
  late List<Object?> secure;
  PaymentResult? result;
  var closed = false;

  setUpAll(() => initializeDateFormatting('tr'));

  setUp(() {
    repo = FakePaymentRepository();
    secure = [];
    result = null;
    closed = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SecureScreen.channel, (call) async {
      secure.add(call.arguments);
      return null;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SecureScreen.channel, null));

  /// Ödeme ekranını bir önceki sayfadan açar (sonuç `Navigator.pop` ile döner); banka görünümü sahte.
  Future<void> open(WidgetTester tester, {PaymentRequest request = _request}) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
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
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<PaymentResult>(
                    MaterialPageRoute(
                      builder: (_) => PaymentView(
                        request: request,
                        createViewModel: () => PaymentViewModel(repo, request: request, now: () => DateTime(2026, 12, 5), wait: (_) async {}),
                        bankViewBuilder: (context, page, {required onReturned, required onFailed, required onReplied}) => Column(
                          children: [
                            Text('banka ${page.uri.path} ${page.body?['anahtar']}'),
                            TextButton(onPressed: onReturned, child: const Text('bankadan dön')),
                            TextButton(onPressed: onReplied, child: const Text('banka siteye döndü')),
                          ],
                        ),
                      ),
                    ),
                  );
                  closed = true;
                },
                child: const Text('öde'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öde'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, {String number = '4543600299100712'}) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), number);
    await tester.enterText(fields.at(1), '1230');
    await tester.enterText(fields.at(2), '123');
    await tester.pump();
  }

  String text(WidgetTester tester, int i) => tester.widget<TextField>(find.byType(TextField).at(i)).controller!.text;

  testWidgets('test sürümünde test kartı gösterilir; "Kartı doldur" alanları doldurur ve kart bankaya gider', (tester) async {
    await open(tester);
    expect(find.text('Test kartı · yalnız test sürümünde görünür'), findsOneWidget);

    await tester.tap(find.text('Kartı doldur'));
    await tester.pump();
    expect((text(tester, 0), text(tester, 1), text(tester, 2)), ('4938 4101 5770 5591', '12/29', '453'));

    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    final (_, card) = repo.starts.single;
    expect((card.number, card.expiryMonth, card.expiryYear, card.cvv), ('4938410157705591', 12, 2029, '453'));
  });

  testWidgets('kart → 3D ara sayfası → dönüş → doğrulama → ödendi; ekran görüntüsü kilidi açılır ve kapanır', (tester) async {
    await open(tester);
    expect(find.text('Yüzme Kursu'), findsOneWidget);
    expect(find.text('120,00 ₺'), findsOneWidget);
    expect(find.text('Tek çekim'), findsOneWidget);
    expect(secure, [true]);

    await fill(tester);
    expect(text(tester, 0), '4543 6002 9910 0712');
    expect(text(tester, 1), '12/30');
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();

    expect(find.text('banka /odeme/3d/GK1 anahtar-1'), findsOneWidget);
    expect(find.text('3D Secure doğrulaması'), findsOneWidget);
    final (_, card) = repo.starts.single;
    expect((card.number, card.expiryMonth, card.expiryYear), ('4543600299100712', 12, 2030));

    repo.statuses.add(const Success(PaymentStatus.completed));
    await tester.tap(find.text('bankadan dön'));
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(result?.outcome, PaymentOutcome.success);
    expect(result?.closed, isFalse);
    expect(secure, [true, false]);
  });

  testWidgets(
    'iOS: örtünün açıklaması uygulamanın dilinde gönderilir (kayıt sürerken boş ekranın nedeni)',
    (tester) async {
      await open(tester);
      const reason = 'Ekran kaydedilirken ya da paylaşılırken kart bilgileri gizlenir. Kaydı durdurunca görünür; çıkmak için geri dönebilirsin.';
      expect(secure, [true, reason]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('geçersiz kart gönderilmez; sunucunun alan hatası gösterilir ve kart alanları silinir', (tester) async {
    await open(tester);
    await fill(tester, number: '4543600299100713');
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pump();
    expect(find.text('Kart numarasını kontrol et.'), findsOneWidget);
    expect(repo.starts, isEmpty);

    repo.startResult = const Failure(ValidationException(code: 'kart.cvv_gecersiz'));
    await fill(tester);
    expect(find.text('Kart numarasını kontrol et.'), findsNothing);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();

    expect(find.text('Güvenlik kodu 3 hane olmalı.'), findsOneWidget);
    expect([for (var i = 0; i < 4; i++) text(tester, i)], ['', '', '', ''], reason: 'yanıt gelince kart verisi alanlarda kalmaz');
    expect(closed, isFalse);
  });

  testWidgets('3D\'den çıkış onaylanır; banka sonucu yoksa form not ile yeniden açılır', (tester) async {
    await open(tester);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Geri'));
    await tester.pumpAndSettle();
    expect(find.text('Ödemeden çıkılsın mı?'), findsOneWidget);
    await tester.tap(find.text('Devam et'));
    await tester.pumpAndSettle();
    expect(find.text('bankadan dön'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Geri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Çık'));
    await tester.pumpAndSettle();

    expect(find.text('3D Secure doğrulaması tamamlanmadı; kartından tahsilat yapılmadı. Tekrar deneyebilirsin.'), findsOneWidget);
    expect(repo.statusChecks, hasLength(PaymentViewModel.closedPolls));
    expect(closed, isFalse);
  });

  testWidgets('banka siteye döndükten sonra çıkılırsa "tahsilat yapılmadı" denmez; sonuç yoksa ekran "bekleniyor" ile kapanır', (tester) async {
    await open(tester);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('banka siteye döndü'));

    await tester.tap(find.bySemanticsLabel('Geri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Çık'));
    await tester.pumpAndSettle();

    expect(repo.statusChecks, hasLength(PaymentViewModel.maxPolls));
    expect((closed, result?.outcome), (true, PaymentOutcome.pending));
    expect(find.textContaining('tahsilat yapılmadı'), findsNothing);
  });

  testWidgets('aynı başvuruda birden çok ödeme: sıra ve not gösterilir', (tester) async {
    await open(tester, request: const PaymentRequest(registrationId: 'k2', amount: 80, title: 'Yüzme Kursu', step: 2, steps: 2));
    expect(find.text('Ödeme 2/2'), findsOneWidget);
    expect(find.textContaining('Eşlik eden velinin kaydı ayrıca ödenir'), findsOneWidget);
  });

  testWidgets('banka reddetti → "Kart onaylanmadı" uyarısı, Tamam ile ekran gerekçe ve "kayıt kapandı" ile kapanır', (tester) async {
    await open(tester);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    repo.statuses.add(const Success(PaymentStatus.failed));
    await tester.tap(find.text('bankadan dön'));
    // Arkada doğrulama göstergesi döner (pumpAndSettle bitmez): uyarının açılması beklenir.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Kart onaylanmadı'), findsOneWidget);
    expect(find.textContaining('Kart numarasını, son kullanma tarihini ve güvenlik kodunu kontrol et'), findsOneWidget);
    expect(closed, false);
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    expect(find.text('Kart onaylanmadı'), findsNothing);
    expect((result?.outcome, result?.closed), (PaymentOutcome.failed, true));
    expect(result?.message, startsWith('Ödeme tamamlanamadı.'));
  });

  testWidgets('formda geri → sonuç yok (vazgeçti)', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Geri'));
    await tester.pumpAndSettle();
    expect((closed, result), (true, null));
  });
}
