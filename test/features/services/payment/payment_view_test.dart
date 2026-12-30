import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/secure_screen.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view/payment_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view_model/payment_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/widgets/test_card_notice.dart';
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
  Future<void> open(WidgetTester tester, {PaymentRequest request = _request, DateTime Function()? now, bool showTestCard = true}) async {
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
                        createViewModel: () => PaymentViewModel(repo, request: request, now: now ?? () => DateTime(2026, 12, 5), wait: (_) async {}),
                        showTestCard: showTestCard,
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

  testWidgets('ödeme öncesi onaylar: hepsi işaretlenmeden "öde" kapalı; metin açılır, kart alanları korunur; 422 kutuları sıfırlar', (tester) async {
    final semantics = tester.ensureSemantics();
    repo.consentResults = [
      const Success([
        PaymentConsent(id: 'm1', title: 'Ön bilgilendirme', body: '<p>Hizmetin <strong>bedeli</strong></p>'),
        PaymentConsent(id: 'm2', title: 'Mesafeli satış sözleşmesi', body: '<p>Sözleşme</p>'),
      ]),
    ];
    await open(tester, showTestCard: false);
    AppButton pay() => tester.widget<AppButton>(find.widgetWithText(AppButton, '120,00 ₺ öde'));
    final first = find.bySemanticsLabel('Ön bilgilendirme metnini okudum, onaylıyorum, zorunlu');
    final second = find.bySemanticsLabel('Mesafeli satış sözleşmesi metnini okudum, onaylıyorum, zorunlu');
    expect(find.text('Ödeme öncesi onaylar'), findsOneWidget);
    expect(find.text('Ödemek için yukarıdaki metinlerin hepsini onayla.'), findsOneWidget);
    expect(pay().onPressed, isNull);

    await fill(tester);
    final read = find.bySemanticsLabel('Ön bilgilendirme metnini oku');
    await tester.ensureVisible(read);
    await tester.pumpAndSettle();
    await tester.tap(read);
    await tester.pumpAndSettle();
    expect(find.textContaining('Hizmetin bedeli', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
    expect(text(tester, 0), '4543 6002 9910 0712');

    await tester.tap(first);
    await tester.pump();
    expect(tester.getSemantics(first), containsSemantics(hasCheckedState: true, isChecked: true));
    expect(pay().onPressed, isNull);
    await tester.tap(second);
    await tester.pump();
    expect(find.text('Ödemek için yukarıdaki metinlerin hepsini onayla.'), findsNothing);
    expect(pay().onPressed, isNotNull);

    repo.startResult = const Failure(ValidationException(code: 'onay.gecersiz_metin', serverMessage: 'Sayfayı yenileyin'));
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    expect(repo.sentConsentIds.single, ['m1', 'm2']);
    expect(repo.consentRequests, hasLength(2));
    expect(find.textContaining('Onay metni güncellendi.'), findsOneWidget);
    expect(find.text('Sayfayı yenileyin'), findsNothing);
    expect(pay().onPressed, isNull);
    expect(tester.getSemantics(first), containsSemantics(hasCheckedState: true, isChecked: false));
    semantics.dispose();
  });

  testWidgets('onay bölümü dar ekranda ve 2 kat yazıda taşmaz', (tester) async {
    repo.consentResults = [
      const Success([PaymentConsent(id: 'm1', title: 'Mesafeli hizmet satış sözleşmesi ve ön bilgilendirme formu', body: '<p>x</p>')]),
    ];
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, showTestCard: false);
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Oku'), 100, scrollable: find.byType(Scrollable).first);
    expect(find.text('Ödeme öncesi onaylar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('yayında ödeme metni yoksa onay bölümü çizilmez, "öde" açık', (tester) async {
    await open(tester);
    expect(find.text('Ödeme öncesi onaylar'), findsNothing);
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, '120,00 ₺ öde')).onPressed, isNotNull);
  });

  testWidgets('onay isteniyor ama metinler alınamadı: "Tekrar dene" listeyi getirir', (tester) async {
    repo
      ..consentResults = [
        const Failure(NetworkException()),
        const Failure(NetworkException()),
        const Success([PaymentConsent(id: 'm1', title: 'Sözleşme', body: '<p>x</p>')]),
      ]
      ..startResult = const Failure(ValidationException(code: 'odeme.onay_eksik'));
    await open(tester, showTestCard: false);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    expect(find.textContaining('yüklenemedi'), findsOneWidget);
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Sözleşme metnini okudum, onaylıyorum'), findsOneWidget);
    expect(find.textContaining('yüklenemedi'), findsNothing);
  });

  testWidgets('test sürümünde test kartı gösterilir; "Kartı doldur" alanları doldurur ve kart bankaya gider', (tester) async {
    await open(tester);
    expect(find.text('Test kartı · yalnız test sürümünde görünür'), findsOneWidget);
    expect(find.textContaining('Test kartı 1/'), findsNothing);

    await tester.tap(find.text('Kartı doldur'));
    await tester.pump();
    expect((text(tester, 0), text(tester, 1), text(tester, 2), text(tester, 3)), ('4938 4101 5770 5591', '12/29', '453', 'TEST KULLANICI'));
    expect(find.text('Test kartı 1/6'), findsOneWidget);
    expect(find.textContaining('3D Secure şifresi 123456'), findsOneWidget);

    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    final (_, card) = repo.starts.single;
    expect((card.number, card.expiryMonth, card.expiryYear, card.cvv), ('4938410157705591', 12, 2029, '453'));
  });

  testWidgets('test kartı düğmesi her basışta sıradaki kartı doldurur, altıncıdan sonra başa döner', (tester) async {
    await open(tester);
    const expected = [
      ('4938 4101 5770 5591', '12/29', '453'),
      ('5421 1901 2209 0656', '04/28', '916'),
      ('5421 1901 2294 4522', '04/28', '466'),
      ('5521 0101 4082 9928', '12/29', '691'),
      ('4938 4101 0906 8353', '12/29', '503'),
      ('6501 7001 2215 3568', '11/28', '488'),
      ('4938 4101 5770 5591', '12/29', '453'),
    ];
    for (final (i, card) in expected.indexed) {
      await tester.tap(find.text(i == 0 ? 'Kartı doldur' : 'Sıradaki kartı doldur'));
      await tester.pump();
      expect((text(tester, 0), text(tester, 1), text(tester, 2)), card, reason: '${i + 1}. basış');
      expect(text(tester, 3), 'TEST KULLANICI');
      expect(find.text('Test kartı ${i % 6 + 1}/6'), findsOneWidget);
      // Kutudaki ayrıntı da formdaki kartı gösterir.
      expect(find.textContaining(card.$1), findsNWidgets(2));
    }

    // Sıradaki kart bankaya gider.
    await tester.tap(find.text('Sıradaki kartı doldur'));
    await tester.pump();
    expect(find.text('Test kartı 2/6'), findsOneWidget);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    final (_, card) = repo.starts.single;
    expect((card.number, card.expiryMonth, card.expiryYear, card.cvv), ('5421190122090656', 4, 2028, '916'));
  });

  testWidgets('test kartı düğmesi ekran okuyucuda adıyla okunur ve en az 48 px', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.bySemanticsLabel('Kartı doldur'), findsOneWidget);
    expect(tester.getSize(find.ancestor(of: find.text('Kartı doldur'), matching: find.byType(AppButton))).height, greaterThanOrEqualTo(48));
    semantics.dispose();
  });

  testWidgets('gerçek sürümde test kartı kutusu ve doldurma düğmesi görünmez', (tester) async {
    await open(tester, showTestCard: false);
    expect(find.text('Kart bilgileri'), findsOneWidget);
    expect(find.text('Test kartı · yalnız test sürümünde görünür'), findsNothing);
    expect(find.text('Kartı doldur'), findsNothing);
    expect(find.text('Sıradaki kartı doldur'), findsNothing);
    expect(find.byType(TestCardNotice), findsNothing);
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

    repo.statuses.add(const Success(PaymentState.completed));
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

  testWidgets('banka reddetti, yer tutuluyor → neden, son an, kalan süre; "Başka kartla dene" aynı kayıtla yeniden öder', (tester) async {
    await open(tester);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    repo.statuses.add(
      Success(PaymentState(PaymentStatus.pending, retryable: true, rejection: PaymentRejection.bankDeclined, holdUntil: DateTime(2026, 12, 5, 0, 15))),
    );
    await tester.tap(find.text('bankadan dön'));
    // Sayaç saniyede bir yenilenir (pumpAndSettle bitmez).
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(closed, isFalse, reason: 'banka reddi ekranı kapatmaz');
    expect(find.text('Ödeme alınamadı'), findsOneWidget);
    expect(find.text('Bankan ödemeyi onaylamadı. Başka bir kartla dene ya da bankanı ara.'), findsOneWidget);
    expect(find.textContaining('5 Aralık 00:15 saatine kadar sana ayrılı'), findsOneWidget);
    expect(find.text('Kalan süre: 15:00'), findsOneWidget);
    expect(find.textContaining('yeniden kaydol'), findsNothing, reason: 'redde "yeniden kaydol" denmez');

    await tester.tap(find.text('Başka kartla dene'));
    await tester.pumpAndSettle();
    expect(find.text('Kart bilgileri'), findsOneWidget);
    await fill(tester, number: '4938410157705591');
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    expect(repo.starts.map((s) => s.$1), ['k1', 'k1']);
    repo.statuses.add(const Success(PaymentState.completed));
    await tester.tap(find.text('bankadan dön'));
    await tester.pumpAndSettle();
    expect((closed, result?.outcome), (true, PaymentOutcome.success));
  });

  testWidgets('redden sonra sayaç sıfırlanınca ekran "yeniden kaydol" gerekçesiyle kapanır', (tester) async {
    var clock = DateTime(2026, 12, 5);
    await open(tester, now: () => clock);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    repo.statuses.add(
      Success(PaymentState(PaymentStatus.pending, retryable: true, rejection: PaymentRejection.connection, holdUntil: DateTime(2026, 12, 5, 0, 0, 3))),
    );
    await tester.tap(find.text('bankadan dön'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kalan süre: 00:03'), findsOneWidget);

    clock = DateTime(2026, 12, 5, 0, 0, 3);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect((closed, result?.outcome, result?.closed), (true, PaymentOutcome.failed, true));
    expect(result?.message, startsWith('Ödeme süresi dolduğu için ayrılan yerin bırakıldı'));
  });

  testWidgets('kayıt kapandı (BASARISIZ) → ekran "yeniden kaydol" gerekçesiyle kapanır', (tester) async {
    await open(tester);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();
    repo.statuses.add(const Success(PaymentState(PaymentStatus.failed)));
    await tester.tap(find.text('bankadan dön'));
    await tester.pumpAndSettle();

    expect((result?.outcome, result?.closed), (PaymentOutcome.failed, true));
    expect(result?.message, endsWith('Tekrar denemek için programa yeniden kaydol.'));
  });

  testWidgets('kardeş indirimi (422 kayit.kardes_odemesi_once): ekran sunucunun gerekçesiyle kapanır, kayıt kapanmaz', (tester) async {
    const why = 'Kardeş indirimi Yüzme kaydına bağlı. Önce o kaydın ödemesini tamamlayın.';
    repo.startResult = const Failure(ValidationException(code: PaymentResult.siblingFirstCode, serverMessage: why));
    await open(tester);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();

    expect((closed, result?.outcome, result?.closed, result?.message), (true, PaymentOutcome.failed, false, why));
    expect(result?.siblingFirst, isTrue);
  });

  testWidgets('3D\'siz POS reddi (422 odeme.red_*): form açık kalır, neden satır içinde', (tester) async {
    repo.startResult = const Failure(ValidationException(code: 'odeme.red_baglanti', serverMessage: 'ham banka iletisi'));
    await open(tester);
    await fill(tester);
    await tester.tap(find.text('120,00 ₺ öde'));
    await tester.pumpAndSettle();

    expect(closed, isFalse);
    expect(find.text('Bankaya şu an ulaşılamıyor. Birkaç dakika sonra yeniden dene.'), findsOneWidget);
    expect(find.text('ham banka iletisi'), findsNothing);
    expect(find.text('120,00 ₺ öde'), findsOneWidget);
  });

  testWidgets('formda geri → sonuç yok (vazgeçti)', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Geri'));
    await tester.pumpAndSettle();
    expect((closed, result), (true, null));
  });
}
