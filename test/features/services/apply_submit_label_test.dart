import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/application_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/cart_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/facility_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view/application_form_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/application_form_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../events/discover_test_app.dart';
import 'svc_fixtures.dart';

class _MockEventRepository extends Mock implements EventRepository {}

/// Başvuru formunun gönder düğmesi (site `basvuru` sayfası `dugmeEtiketi`, ortak karar 0071): `BASVUR` → "Başvuruyu
/// gönder", ücretli → "Kaydol ve öde", ücretsiz → "Kaydı tamamla"; `YOK` → düğme yok.
void main() {
  late MockFacilityRepository facility;
  late MockCartRepository cart;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerFallbackValue(DateTime(2026));
  });

  setUp(() {
    facility = MockFacilityRepository();
    cart = MockCartRepository();
    when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([]));
    when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(), deadline: null)));
    when(
      () => cart.precheck(
        programId: any(named: 'programId'),
        participantId: any(named: 'participantId'),
        groupId: any(named: 'groupId'),
        sessionId: any(named: 'sessionId'),
      ),
    ).thenAnswer((_) async => const Success(Precheck()));
    when(
      () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
    ).thenAnswer((_) async => const Failure(NotFoundException()));
    sl
      ..registerSingleton<FacilityRepository>(facility)
      ..registerSingleton<CartRepository>(cart)
      ..registerSingleton<ApplicationRepository>(MockApplicationRepository())
      ..registerSingleton<PaymentLauncher>(MockPaymentLauncher());
  });

  tearDown(sl.reset);

  late ApplicationFormViewModel vm;

  Future<void> pump(WidgetTester tester, {RegistrationAction action = RegistrationAction.register, bool paid = false, num fee = 0}) async {
    when(() => facility.programApplication(any())).thenAnswer(
      (_) async => Success(ProgramApplication(programId: 'p1', title: 'Atölye', participants: const [kSelf], action: action, paid: paid, fee: fee)),
    );
    const args = ApplicationFormArgs(programId: 'p1', participantId: 'usr-demo');
    final prefs = await testUiPrefs();
    await tester.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ApplicationFormView(
            args: args,
            createViewModel: () => vm = ApplicationFormViewModel(
              facility,
              cart,
              _MockEventRepository(),
              applications: MockApplicationRepository(),
              payment: MockPaymentLauncher(),
              args: args,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('ücretsiz KAYDOL → "Kaydı tamamla"', (tester) async {
    await pump(tester);
    expect(find.widgetWithText(AppButton, 'Kaydı tamamla'), findsOneWidget);
    expect(find.text('Satın al'), findsNothing);
  });

  testWidgets('ücretli KAYDOL → "Kaydol ve öde"', (tester) async {
    await pump(tester, paid: true);
    expect(find.widgetWithText(AppButton, 'Kaydol ve öde'), findsOneWidget);
  });

  testWidgets('BASVUR (ücretli de olsa) → "Başvuruyu gönder"', (tester) async {
    await pump(tester, action: RegistrationAction.apply, paid: true);
    expect(find.widgetWithText(AppButton, 'Başvuruyu gönder'), findsOneWidget);
    expect(find.text('Kaydol ve öde'), findsNothing);
  });

  testWidgets('ücretli kayıtta belge yüklenince → "Başvuruyu gönder" ve ödemenin sonra açılacağı notu', (tester) async {
    const doc = RequiredDocument(id: 's1', name: 'Sağlık raporu', required: false);
    const note = "Belgelerin incelendikten sonra uygun bulunursa ödeme adımı açılır; ödemeyi Başvurularım'dan yaparsın.";
    when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([doc]));
    when(
      () => cart.uploadRegistrationDocument(path: any(named: 'path'), name: any(named: 'name'), childId: any(named: 'childId')),
    ).thenAnswer((_) async => const Success('b-1'));
    await pump(tester, paid: true, fee: 250);
    expect(find.widgetWithText(AppButton, 'Kaydol ve öde'), findsOneWidget);
    expect(find.text(note), findsNothing);
    await vm.uploadDocument(doc, path: '/r.jpg', name: 'r.jpg');
    await tester.pump();
    expect(find.widgetWithText(AppButton, 'Başvuruyu gönder'), findsOneWidget);
    expect(find.text(note), findsOneWidget);
  });

  testWidgets('YOK → gönder düğmesi yok', (tester) async {
    await pump(tester, action: RegistrationAction.none);
    expect(find.text('Başvuru bilgileri'), findsOneWidget);
    for (final t in ['Kaydı tamamla', 'Kaydol ve öde', 'Başvuruyu gönder']) {
      expect(find.widgetWithText(AppButton, t), findsNothing);
    }
  });
}
