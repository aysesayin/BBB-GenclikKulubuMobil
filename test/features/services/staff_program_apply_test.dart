import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/application_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/cart_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/facility_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view/application_form_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/application_form_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view_model/cart_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/widgets/staff_only_parts.dart';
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

const _note = 'Bu program yalnız belediye ve bağlı kuruluş personeline açık.';
const _staffLine = DiscountLine(code: DiscountLine.staffCode, name: 'Personel indirimi', amount: 200);

/// Başvuru formunda personele özel program (ortak karar 0078) ve kayıt özetindeki indirim önizlemesi
/// (`indirim/onizleme`, mobil-program-kayit §8).
void main() {
  late MockFacilityRepository facility;
  late MockCartRepository cart;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerFallbackValue(DateTime(2026));
  });

  void stubPrecheck(Precheck p) => when(
    () => cart.precheck(
      programId: any(named: 'programId'),
      participantId: any(named: 'participantId'),
      groupId: any(named: 'groupId'),
      sessionId: any(named: 'sessionId'),
    ),
  ).thenAnswer((_) async => Success(p));

  void stubConditions(ApiResult<ProgramConditions> r) => when(
    () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
  ).thenAnswer((_) async => r);

  void stubPreview(ApiResult<DiscountPreview> r) => when(
    () => cart.discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')),
  ).thenAnswer((_) async => r);

  setUp(() {
    facility = MockFacilityRepository();
    cart = MockCartRepository();
    when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([]));
    when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(), deadline: null)));
    stubPrecheck(const Precheck());
    stubConditions(const Success(ProgramConditions()));
    when(() => facility.programApplication(any())).thenAnswer(
      (_) async => const Success(
        ProgramApplication(programId: 'p1', title: 'Personel Yogası', participants: [kSelf, kChild], paid: true, fee: 1000),
      ),
    );
    sl
      ..registerSingleton<FacilityRepository>(facility)
      ..registerSingleton<CartRepository>(cart)
      ..registerSingleton<ApplicationRepository>(MockApplicationRepository())
      ..registerSingleton<PaymentLauncher>(MockPaymentLauncher());
  });

  tearDown(sl.reset);

  const args = ApplicationFormArgs(programId: 'p1', participantId: 'usr-demo', source: ApplySource.event);

  ApplicationFormViewModel build({ApplicationFormArgs a = args}) => ApplicationFormViewModel(
    facility,
    cart,
    _MockEventRepository(),
    applications: MockApplicationRepository(),
    payment: MockPaymentLauncher(),
    args: a,
  );

  const audienceMissing = ProgramConditions(
    items: [ConditionItem(id: 'k1', type: ConditionItem.audienceType, required: true, status: ConditionStatus.missing)],
  );

  group('hedef kitle (personele özel)', () {
    test('şartlarda HEDEF_KITLE EKSIK → gönderim kapalı', () async {
      stubConditions(const Success(audienceMissing));
      final vm = build();
      await vm.load();
      expect((vm.outsideAudience, vm.blocked, vm.canSubmit), (true, true, false));
    });

    test('ön denetim nedeni uygunluk.hedef_kitle → gönderim kapalı', () async {
      stubPrecheck(
        const Precheck(
          block: PrecheckItem(code: ApplicationFormViewModel.ineligibleCode, message: 'Başvuru uygun değil.'),
          reasons: [PrecheckItem(code: ConditionItem.audienceReasonCode, message: 'Bu program personele özeldir.')],
        ),
      );
      final vm = build();
      await vm.load();
      expect(vm.outsideAudience, isTrue);
    });

    test('yer tutma 422 nedenler[].kod = uygunluk.hedef_kitle', () {
      const e = ValidationException(
        code: 'sepet.uygunsuz',
        extras: {
          'nedenler': [
            {'kod': 'uygunluk.hedef_kitle', 'mesaj': 'Bu program personele özeldir.'},
          ],
        },
      );
      expect(audienceBlocked(error: e), isTrue);
      expect(audienceBlocked(error: const ValidationException(code: 'uygunluk.hedef_kitle')), isTrue);
      expect(audienceBlocked(error: const ValidationException(code: 'sepet.uygunsuz')), isFalse);
      expect(audienceBlocked(), isFalse);
    });

    test('HEDEF_KITLE sağlanıyorsa engel yok', () async {
      stubConditions(
        const Success(
          ProgramConditions(
            items: [ConditionItem(id: 'k1', type: ConditionItem.audienceType, required: true, status: ConditionStatus.met)],
          ),
        ),
      );
      final vm = build();
      await vm.load();
      expect(vm.outsideAudience, isFalse);
    });
  });

  group('indirim önizlemesi (başvuru formu)', () {
    test('ücretli programda kendisi için: tutar ve kişi gönderilir, satırlar ve toplam', () async {
      stubPreview(const Success(DiscountPreview(listPrice: 1000, totalDiscount: 200, finalPrice: 800, lines: [_staffLine])));
      final vm = build();
      await vm.load();
      verify(() => cart.discountPreview(programId: 'p1', amount: 1000)).called(1);
      expect(vm.discountLines, [_staffLine]);
      expect((vm.summaryFee, vm.summaryTotal), (1000, 800));
    });

    test('çocuk seçilince çocuğun kimliğiyle yeniden istenir', () async {
      stubPreview(const Success(DiscountPreview(lines: [_staffLine])));
      final vm = build();
      await vm.load();
      vm.selectParticipant(kChild.id);
      expect(vm.discountLines, isEmpty); // önceki kişinin indirimi gösterilmez
      await pumpEventQueue();
      verify(() => cart.discountPreview(programId: 'p1', amount: 1000, childId: kChild.id)).called(1);
      expect(vm.discountLines, [_staffLine]);
    });

    test('çocuk oturumunda 403 → satır yok, gönderim engellenmez', () async {
      stubPreview(const Failure(ForbiddenException(code: 'cocuk.veli_gerekli')));
      final vm = build();
      await vm.load();
      expect(vm.discountLines, isEmpty);
      expect(vm.blocked, isFalse);
    });

    test('indirim kapalı (boş ya da sıfır tutarlı döküm) → satır yok', () async {
      stubPreview(const Success(DiscountPreview(lines: [DiscountLine(code: DiscountLine.staffCode, amount: 0)])));
      final vm = build();
      await vm.load();
      expect(vm.discountLines, isEmpty);
    });

    test('ücretsiz programda, ücret muafiyetinde ve seans akışında istenmez', () async {
      when(() => facility.programApplication(any())).thenAnswer(
        (_) async => const Success(ProgramApplication(programId: 'p1', participants: [kSelf])),
      );
      await build().load();
      when(() => facility.programApplication(any())).thenAnswer(
        (_) async => const Success(ProgramApplication(programId: 'p1', participants: [kSelf], paid: true, fee: 1000)),
      );
      stubConditions(const Success(ProgramConditions(feeExemption: 'engelli')));
      await build().load();
      stubConditions(const Success(ProgramConditions()));
      await build(a: const ApplicationFormArgs(programId: 'p1', participantId: 'usr-demo')).load();
      verifyNever(() => cart.discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')));
    });
  });

  group('başvuru formu ekranı', () {
    Future<void> pump(WidgetTester tester) async {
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
            home: ApplicationFormView(args: args, createViewModel: build),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    testWidgets('hedef kitle dışı → gönder düğmesi yerine açıklama', (tester) async {
      stubConditions(const Success(audienceMissing));
      await pump(tester);
      expect(find.text(_note), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Kaydol ve öde'), findsNothing);
    });

    testWidgets('uygunluk.hedef_kitle nedeniyle de açıklama', (tester) async {
      stubPrecheck(
        const Precheck(
          block: PrecheckItem(code: ApplicationFormViewModel.ineligibleCode, message: 'Başvuru uygun değil.'),
          reasons: [PrecheckItem(code: ConditionItem.audienceReasonCode, message: 'Bu program personele özeldir.')],
        ),
      );
      await pump(tester);
      expect(find.text(_note), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Kaydol ve öde'), findsNothing);
    });

    testWidgets('indirim satırı varsa kayıt özeti: dönem ücreti, personel indirimi, toplam', (tester) async {
      stubPreview(const Success(DiscountPreview(lines: [_staffLine])));
      await pump(tester);
      await tester.scrollUntilVisible(find.text('Kayıt özeti'), 200);
      expect(find.text('Dönem ücreti'), findsOneWidget);
      expect(find.text('Personel indirimi'), findsOneWidget);
      expect(find.text('Toplam'), findsOneWidget);
      expect(find.widgetWithText(AppButton, 'Kaydol ve öde'), findsOneWidget);
    });

    testWidgets('döküm boş ya da 403 → kayıt özeti yok', (tester) async {
      stubPreview(const Failure(ForbiddenException()));
      await pump(tester);
      expect(find.text('Kayıt özeti'), findsNothing);
      expect(find.text('Personel indirimi'), findsNothing);
      expect(find.widgetWithText(AppButton, 'Kaydol ve öde'), findsOneWidget);
    });
  });

  group('satın alma özeti (seans akışı)', () {
    late MockPaymentLauncher payment;

    setUp(() {
      payment = MockPaymentLauncher();
      when(() => cart.cart()).thenAnswer((_) async => Success(cartSnapshot(kNow.add(const Duration(minutes: 5)))));
      when(() => cart.discounts()).thenAnswer((_) async => const Success(<EligibleDiscount>[]));
      when(() => cart.coupons()).thenAnswer((_) async => const Success(CouponWallet()));
    });

    CartViewModel buildCart() => CartViewModel(cart, payment: payment, now: () => kNow, autoDiscounts: true);

    test('kalem başına önizleme; satırlar ödenecekten düşülür', () async {
      stubPreview(const Success(DiscountPreview(lines: [DiscountLine(code: DiscountLine.staffCode, amount: 20)])));
      final vm = buildCart();
      await vm.load();
      verify(() => cart.discountPreview(programId: kCartItem.itemId, amount: 100)).called(1);
      expect(vm.discountLines, const [DiscountLine(code: DiscountLine.staffCode, amount: 20)]);
      expect(vm.total, 80);
    });

    test('403 ya da boş döküm → satır yok, toplam değişmez', () async {
      stubPreview(const Failure(ForbiddenException()));
      final vm = buildCart();
      await vm.load();
      expect(vm.discountLines, isEmpty);
      expect(vm.total, 100);
    });

    test('elle indirim seçilen (mock) akışta önizleme istenmez', () async {
      final vm = CartViewModel(cart, payment: payment, now: () => kNow);
      await vm.load();
      verifyNever(() => cart.discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')));
    });
  });
}
