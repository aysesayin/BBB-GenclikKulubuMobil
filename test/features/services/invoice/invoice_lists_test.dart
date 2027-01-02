import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/services/push/push_payload.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/picked_files.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/invoice.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/athlete_dues.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/application_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/invoice_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/training_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/applications_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/widgets/application_card.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view/dues_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import '../../events/discover_test_app.dart';
import '../../training/training_fakes.dart';
import 'invoice_fakes.dart';

class _Apps extends Mock implements ApplicationRepository {}

class _Launcher extends Mock implements PaymentLauncher {}

void main() {
  late FakeInvoiceRepository invoices;
  late _Apps apps;
  const app = Application(id: 'k1', title: 'Yüzme', status: ApplicationStatus.approved);

  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() {
    LoadableViewModel.clearMemo();
    invoices = FakeInvoiceRepository()
      ..list = const Success([
        Invoice(id: 'f1', registrationId: 'k1', status: InvoiceStatus.issued, hasPdf: true),
        Invoice(id: 'f2', duesPaymentId: 'o1', status: InvoiceStatus.preparing),
      ]);
    apps = _Apps();
    when(apps.list).thenAnswer((_) async => const Success([app]));
    when(apps.offers).thenAnswer((_) async => const Success([]));
    when(apps.refundRequests).thenAnswer((_) async => const Success([]));
    sl.registerSingleton<InvoiceRepository>(invoices);
  });
  tearDown(sl.reset);

  ApplicationsViewModel build({bool readOnly = false}) =>
      ApplicationsViewModel(apps, payment: _Launcher(), invoices: invoices, readOnly: readOnly);

  test('Başvurularım: fatura kaydıyla eşleşir; okunamazsa liste yine gelir; çocukta istenmez', () async {
    final vm = build();
    await vm.load();
    expect([for (final i in vm.invoicesOf(app)) i.id], ['f1']);
    invoices.list = const Failure(NetworkException());
    await vm.load();
    expect(vm.invoicesOf(app), isEmpty);
    expect(vm.visible, hasLength(1));

    invoices.listCalls = 0;
    await build(readOnly: true).load();
    expect(invoices.listCalls, 0);
  });

  testWidgets('başvuru kartında fatura düğmesi çıkar', (tester) async {
    final vm = build();
    await vm.load();
    await pumpDiscoverScreen(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: ApplicationCard(app: app, vm: vm, onCancel: () {}, onWithdrawRequest: () {}, onPay: () {}, onToggleTicket: () {}),
        ),
      ),
    );
    expect(find.text('Fatura'), findsOneWidget);
  });

  testWidgets('Aidatlarım: geçmiş satırında iadenin yolu ve fatura durumu', (tester) async {
    sl.registerSingleton<TrainingRepository>(
      FakeTrainingRepository()
        ..payments = const Success([
          DuesPayment(id: 'o1', athlete: 'Ela', amount: 600, status: DuesPaymentStatus.refunded, refundCredit: RefundCredit.balance),
          DuesPayment(id: 'o2', athlete: 'Can', amount: 600, status: DuesPaymentStatus.paid),
        ]),
    );
    await pumpDiscoverScreen(tester, const DuesView());
    await tester.pumpAndSettle();
    expect(find.text('Bakiyene yüklendi'), findsOneWidget);
    expect(find.text('Faturan hazırlanıyor.'), findsOneWidget);
  });

  test('FATURA_BILGISI_EKSIK bildirimi Başvurularım\'ı açar; paylaşılan fatura kopyaları temizlenir', () {
    expect(PushPayload.routeForTarget('/hesabim/profil'), Routes.applications);
    expect([for (final n in ['belgefaturaAbC12', 'share_plus', 'başka']) PickedFiles.isPicked(n)], [true, true, false]);
  });
}
