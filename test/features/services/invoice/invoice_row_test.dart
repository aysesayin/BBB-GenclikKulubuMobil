import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/invoice.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/invoice_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/services/invoice/invoice_pdf.dart';
import 'package:bbb_genclik_kulubu_app/features/services/invoice/widgets/invoice_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../events/discover_test_app.dart';
import 'invoice_fakes.dart';

void main() {
  late FakeInvoiceRepository repo;
  final shared = <String>[];
  var stale = 0;

  setUp(() {
    repo = FakeInvoiceRepository();
    shared.clear();
    stale = 0;
    sl.registerSingleton<InvoiceRepository>(repo);
  });
  tearDown(sl.reset);

  Future<void> pump(WidgetTester tester, Invoice invoice, {bool added = true}) => pumpDiscoverScreen(
    tester,
    Scaffold(
      body: InvoiceRow(
        invoice: invoice,
        name: 'Yüzme',
        onStale: () => stale++,
        share: (bytes, {required name, origin}) async => shared.add('$name:${bytes.length}'),
        openAddressForm: (_) async => added,
      ),
    ),
    size: const Size(320, 640),
  );

  testWidgets('kesildi: belge numarası ve PDF paylaşımı; PDF yoksa düğme pasif', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const Invoice(id: 'f1', status: InvoiceStatus.issued, documentNo: 'GIB2027000000001', hasPdf: true));
    expect(find.text('GIB2027000000001'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Fatura: Yüzme \(PDF\)')), findsOneWidget);
    await tester.tap(find.text('Fatura'));
    await tester.pumpAndSettle();
    expect(shared, ['GIB2027000000001:2']);

    await pump(tester, const Invoice(id: 'f1', status: InvoiceStatus.issued));
    expect(tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNull);
    semantics.dispose();
  });

  testWidgets('indirme hataları uygulamanın metniyle; 404 listeyi yeniler', (tester) async {
    await pump(tester, const Invoice(id: 'f1', status: InvoiceStatus.issued, hasPdf: true));
    for (final (error, text) in <(AppException, String)>[
      (const ValidationException(code: 'efatura.pdf_hazir_degil', serverMessage: 'sunucu'), 'Faturan hazırlanıyor; birkaç dakika sonra tekrar dene.'),
      (const NetworkException(), 'Fatura indirilemedi. Biraz sonra tekrar dene.'),
      (const NotFoundException(), 'Fatura bulunamadı.'),
    ]) {
      repo.pdfResult = Failure(error);
      await tester.tap(find.text('Fatura'));
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
    expect(stale, 1);
    expect(shared, isEmpty);
  });

  testWidgets('adres eksik: form açılır, eklenince bilgi yazar; vazgeçilirse düğme kalır', (tester) async {
    await pump(tester, const Invoice(id: 'f1', status: InvoiceStatus.addressNeeded), added: false);
    await tester.tap(find.text('Adresimi ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Adresimi ekle'), findsOneWidget);
    await pump(tester, const Invoice(id: 'f1', status: InvoiceStatus.addressNeeded));
    await tester.tap(find.text('Adresimi ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Adresin kaydedildi. Faturan kısa süre içinde kesilecek.'), findsOneWidget);
  });

  testWidgets('bekliyor: yalnız kısa durum', (tester) async {
    await pump(tester, const Invoice(id: 'f1', status: InvoiceStatus.preparing));
    expect(find.text('Faturan hazırlanıyor.'), findsOneWidget);
    expect(find.byType(AppButton), findsNothing);
  });

  test('dosya adı belge numarasından, güvenli harflerle', () {
    expect(invoiceFileName('GIB2027/../1'), 'GIB20271.pdf');
    expect(invoiceFileName(''), 'fatura.pdf');
  });
}
