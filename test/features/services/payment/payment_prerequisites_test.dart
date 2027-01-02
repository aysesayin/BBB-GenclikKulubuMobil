import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_ops.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/app_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/invoice_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/cancel_request_sheet.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view/payment_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view_model/payment_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import '../invoice/invoice_fakes.dart';
import 'payment_fakes.dart';

class _App extends Mock implements AppRepository {}

class _Profile extends Mock implements ProfileRepository {}

const _card = CardDraft(number: '4543 6002 9910 0712', expiry: '12/30', cvv: '123');
const _term = RefundTerm(textCode: 'IADE_KOSULU_BAKIYE', textVersion: 'v1', credit: RefundCredit.balance);
const _dues = PaymentRequest.dues(DuesTarget(athleteId: 's1', months: ['2027-01-01']), amount: 600);

Widget _host(Widget child, {Locale locale = const Locale('tr')}) => MaterialApp(
  theme: AppTheme.light,
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: child,
);

void main() {
  late FakePaymentRepository repo;
  late FakeInvoiceRepository invoices;
  late _App app;

  PaymentViewModel build([PaymentRequest request = const PaymentRequest(registrationId: 'k1', amount: 120)]) =>
      PaymentViewModel(repo, request: request, now: () => DateTime(2026, 12, 5), wait: (_) async {});

  setUpAll(() async {
    for (final l in AppLocalizations.supportedLocales) {
      await initializeDateFormatting(l.languageCode);
    }
  });

  setUp(() {
    repo = FakePaymentRepository();
    invoices = FakeInvoiceRepository();
    app = _App();
    final profile = _Profile();
    when(() => app.legalText(any())).thenAnswer((_) async => const Success('<p>Koşul metni</p>'));
    when(profile.accountOperations).thenAnswer((_) async => const Success(AccountOps.allOpen));
    sl
      ..registerSingleton<AppRepository>(app)
      ..registerSingleton<ProfileRepository>(profile)
      ..registerSingleton<InvoiceRepository>(invoices);
  });
  tearDown(sl.reset);

  group('fatura adresi', () {
    test('ön bilgi istiyorsa form yerine adres; eklenince yeniden okunur, hâlâ eksikse söylenir', () async {
      repo.summaryResult = const Success(PaymentSummary(invoiceAddressRequired: true));
      final vm = build();
      expect(await vm.init(), isNull);
      expect((vm.phase, vm.canPay, vm.addressStillMissing), (PaymentPhase.address, false, false));
      await vm.addressAdded();
      expect((vm.phase, vm.addressStillMissing), (PaymentPhase.address, true));
      repo.summaryResult = const Success(PaymentSummary());
      await vm.addressAdded();
      expect((vm.phase, vm.addressStillMissing, vm.canPay), (PaymentPhase.form, false, true));
      expect(repo.starts, isEmpty);
    });

    test('başlatmada 422: ön bilgi istemese de adres açılır (aidatta da), aynı kayıtla devam edilir', () async {
      for (final request in [const PaymentRequest(registrationId: 'k1', amount: 120), _dues]) {
        final vm = build(request);
        await vm.init();
        repo.startResult = const Failure(ValidationException(code: PaymentViewModel.addressRequiredCode, serverMessage: 'siteden ekle'));
        expect(await vm.submit(_card), isNull);
        expect((vm.phase, vm.error), (PaymentPhase.address, null));
        await vm.addressAdded();
        expect(vm.phase, PaymentPhase.form);
      }
      expect(repo.duesInfos, 2);
    });

    test('adresten sonra kayıt kapandıysa ekran gerekçeyle kapanır', () async {
      repo.summaryResult = const Success(PaymentSummary(invoiceAddressRequired: true));
      final vm = build();
      await vm.init();
      repo.summaryResult = const Failure(NotFoundException(serverMessage: 'Süre doldu'));
      expect((await vm.addressAdded())?.reason, PaymentEndReason.closed);
    });
  });

  group('iade koşulu', () {
    test('işaretlenmeden ödenmez; onay her denemede gider; cümle sürümü değişince işaret düşer', () async {
      repo.summaryResult = const Success(PaymentSummary(refundTerm: _term));
      final vm = build();
      await vm.init();
      expect(vm.canPay, isFalse);
      await vm.submit(_card);
      expect(repo.starts, isEmpty);
      vm.acceptRefundTerm(value: true);
      expect(vm.canPay, isTrue);
      await vm.submit(_card);
      await vm.bankClosed();
      expect((vm.phase, vm.canPay), (PaymentPhase.form, true));
      await vm.submit(_card);
      expect(repo.sentRefundTerm, [true, true]);

      vm.consents.refundTerm = const RefundTerm(textCode: 'IADE_KOSULU_BAKIYE', textVersion: 'v2', credit: RefundCredit.balance);
      expect(vm.consents.refundTermAccepted, isFalse);
    });

    test('422: koşul yeniden okunur, not çıkar; kayıt durumu değişmez; okunamazsa "tekrar dene" ile gelir', () async {
      final vm = build(_dues);
      await vm.init();
      repo
        ..startResult = const Failure(ValidationException(code: PaymentViewModel.refundTermMissingCode, serverMessage: 'Sayfayı yenileyin'))
        ..duesInfoResult = const Success(PaymentSummary(refundTerm: _term));
      expect(await vm.submit(_card), isNull);
      expect((vm.phase, vm.notice, vm.canPay), (PaymentPhase.form, PaymentNotice.refundTermMissing, false));
      expect(repo.sentRefundTerm, [false]);

      vm.acceptRefundTerm(value: true);
      repo.duesInfoResult = const Failure(NetworkException());
      await vm.submit(_card);
      expect(vm.notice, PaymentNotice.consentLoadFailed);
      repo.duesInfoResult = const Success(PaymentSummary(refundTerm: _term));
      await vm.reloadConsents();
      expect((vm.notice, vm.consents.refundTermAccepted), (PaymentNotice.refundTermMissing, false));
    });

    test('bilinmeyen metin: kutu yok, onay gitmez; zorunluysa güncelleme istenir', () async {
      repo.summaryResult = const Success(PaymentSummary(refundTerm: RefundTerm(textCode: 'YENI', textVersion: '1')));
      final vm = build();
      await vm.init();
      expect((vm.consents.boxCount, vm.canPay), (0, true));
      repo.startResult = const Failure(ValidationException(code: PaymentViewModel.refundTermMissingCode));
      await vm.submit(_card);
      expect(repo.sentRefundTerm, [false]);
      expect(vm.notice, PaymentNotice.refundTermUnsupported);
    });

    test('ön bilgi okunamazsa ödeme engellenmez', () async {
      repo
        ..summaryResult = const Failure(NetworkException())
        ..duesInfoResult = const Failure(NotFoundException());
      for (final request in [const PaymentRequest(registrationId: 'k1', amount: 120), _dues]) {
        final vm = build(request);
        expect(await vm.init(), isNull);
        expect(vm.canPay, isTrue);
      }
    });
  });

  Future<void> pumpPayment(WidgetTester tester, {Size size = const Size(393, 852), Locale locale = const Locale('tr')}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const request = PaymentRequest(registrationId: 'k1', amount: 120);
    await tester.pumpWidget(
      _host(PaymentView(key: UniqueKey(), request: request, showTestCard: false, createViewModel: () => build(request)), locale: locale),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('iade koşulu kutusu: Türkçe cümle aynen, işaretsiz; "Koşullar" metni açar; işaretlenince "öde" açılır', (tester) async {
    final semantics = tester.ensureSemantics();
    repo.summaryResult = const Success(PaymentSummary(refundTerm: _term));
    await pumpPayment(tester);
    const sentence = 'Para iadesi yapılmadığını, iptal durumunda ücretin bakiye olarak hesabıma yükleneceğini okudum ve kabul ediyorum.';
    expect(find.text(sentence, findRichText: true), findsOneWidget);
    expect(find.text('Ödeme öncesi onaylar'), findsOneWidget);
    expect(find.text('Ödemek için kutuyu işaretleyin.'), findsOneWidget);
    final box = find.bySemanticsLabel('$sentence, zorunlu');
    expect(tester.getSemantics(box), containsSemantics(hasCheckedState: true, isChecked: false));
    await tester.tap(find.text('Koşullar'));
    await tester.pumpAndSettle();
    expect(find.text('Koşul metni', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
    await tester.tap(box);
    await tester.pump();
    expect(find.text('Ödemek için kutuyu işaretleyin.'), findsNothing);
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, '120,00 ₺ öde')).onPressed, isNotNull);
    semantics.dispose();
  });

  testWidgets('yayında iade metni yoksa "Koşullar" çizilmez', (tester) async {
    when(() => app.legalText(any())).thenAnswer((_) async => const Failure(NotFoundException()));
    repo.summaryResult = const Success(PaymentSummary(refundTerm: _term));
    await pumpPayment(tester);
    expect(find.byKey(const Key('refundTermBox')), findsOneWidget);
    expect(find.text('Koşullar'), findsNothing);
  });

  testWidgets('adres formu kart alanlarının yerine gelir; kaydedilince kart formu açılır', (tester) async {
    repo.summaryResult = const Success(PaymentSummary(invoiceAddressRequired: true));
    await pumpPayment(tester);
    expect(find.text('Fatura adresin'), findsOneWidget);
    expect(find.text('Kart numarası'), findsNothing);
    expect(find.widgetWithText(AppButton, '120,00 ₺ öde'), findsNothing);

    await tester.tap(find.text('Kaydet ve devam et'));
    await tester.pumpAndSettle();
    expect(find.text('İlçeni gir.'), findsOneWidget);
    await tester.tap(find.text('İlçe seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nilüfer').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Örnek Mah. Deneme Cad. No: 12/3');
    // Kaydedildi ama hâlâ eksik görünüyor: uyarı çıkar, yazılanlar durur.
    await tester.ensureVisible(find.text('Kaydet ve devam et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet ve devam et'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Adresin henüz görünmüyor.'), findsOneWidget);
    expect(find.text('Örnek Mah. Deneme Cad. No: 12/3'), findsOneWidget);
    expect(find.text('Nilüfer'), findsOneWidget);
    repo.summaryResult = const Success(PaymentSummary());
    await tester.ensureVisible(find.text('Kaydet ve devam et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet ve devam et'));
    await tester.pumpAndSettle();
    expect([for (final s in invoices.sent) s.$1.district], ['Nilüfer', 'Nilüfer']);
    expect(find.text('Fatura adresin'), findsNothing);
    expect(find.widgetWithText(AppButton, '120,00 ₺ öde'), findsOneWidget);
  });

  testWidgets('dar ekran, 2 kat yazı, altı dil: iade kutusu, adres formu ve iptal penceresi taşmaz', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final locale in AppLocalizations.supportedLocales) {
      for (final info in [const PaymentSummary(refundTerm: _term), const PaymentSummary(invoiceAddressRequired: true)]) {
        repo.summaryResult = Success(info);
        await pumpPayment(tester, size: const Size(320, 640), locale: locale);
        expect(tester.takeException(), isNull, reason: '$locale');
      }
      for (final method in ['BAKIYE', 'KUPON']) {
        await tester.pumpWidget(
          _host(
            Scaffold(
              body: SingleChildScrollView(
                child: CancelRequestSheet(
                  key: UniqueKey(),
                  preview: CancelPreview(registrationId: 'k1', paid: 1250, needsApproval: true, refundMethod: method),
                  fallbackTitle: 'Yüzme',
                ),
              ),
            ),
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$locale $method');
      }
    }
  });

  testWidgets('iptal talebi: BAKIYE / KUPON "karta iade" demez (kurum adı gelmese de); PARA ve ön izlemesiz eskisi gibi', (tester) async {
    Future<void> pump(CancelPreview? preview) async {
      await tester.pumpWidget(
        _host(Scaffold(body: SingleChildScrollView(child: CancelRequestSheet(key: UniqueKey(), preview: preview, fallbackTitle: 'Yüzme')))),
      );
      await tester.pumpAndSettle();
    }

    const toCard = 'İade tutarını kurum belirler ve ödediğin karta iade eder.';
    for (final (method, label) in [('BAKIYE', 'Bakiyenize yüklenecek'), ('KUPON', 'Tanımlanacak kupon')]) {
      await pump(CancelPreview(registrationId: 'k1', paid: 400, needsApproval: true, refundMethod: method));
      for (final t in ['Ücret kartınıza geri ödenmeyecek', 'Kartınıza iade', label, 'Kurum belirler', 'İptal ve iade koşulları']) {
        expect(find.text(t), findsOneWidget, reason: '$method: $t');
      }
      expect(find.text(toCard), findsNothing);
    }
    for (final preview in [const CancelPreview(registrationId: 'k1', paid: 400, needsApproval: true, refundMethod: 'PARA'), null]) {
      await pump(preview);
      expect(find.text(toCard), findsOneWidget);
      expect(find.byKey(const Key('cancelNoRefund')), findsNothing);
    }
  });
}
