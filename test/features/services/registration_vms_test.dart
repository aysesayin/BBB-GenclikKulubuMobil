import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/applications_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/submitted_answers_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/application_form_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view_model/cart_item_sent_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/series/view_model/program_periods_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

class _MockEventRepository extends Mock implements EventRepository {}

const _answers = SubmittedApplication(
  answers: [SubmittedAnswer(key: 'OKUL', label: 'Okul', value: 'Okul A'), SubmittedAnswer(key: 'soru:q1', label: 'Alerji?', value: 'HAYIR')],
  healthNote: 'Astım',
);

void main() {
  group('Diğer dönemler', () {
    test('seri listelenir; boşsa bölüm boş durumda', () async {
      final repo = MockFacilityRepository();
      const period = ProgramPeriod(id: 'p2', title: 'Yüzme 2. dönem', registration: RegistrationStatus(code: RegistrationCode.open));
      when(() => repo.programSeries('p1')).thenAnswer((_) async => const Success([period]));
      final vm = ProgramPeriodsViewModel(repo, 'p1');
      await vm.load();
      expect(vm.periods.single.id, 'p2');

      when(() => repo.programSeries('p1')).thenAnswer((_) async => const Success(<ProgramPeriod>[]));
      await vm.load();
      expect(vm.state, isA<ViewEmpty<List<ProgramPeriod>>>());
      expect(vm.periods, isEmpty);
    });
  });

  group('Başvuru bilgilerin', () {
    late MockApplicationRepository apps;
    late String? formFor;

    SubmittedAnswersViewModel build({bool editable = true}) => SubmittedAnswersViewModel(
      apps,
      (id) async {
        formFor = id;
        return const Success(ProgramApplication(programId: 'p1', title: 'Yüzme', fields: [ApplicationField(key: 'OKUL', label: 'Okul')]));
      },
      registrationId: 'k1',
      programId: 'p1',
      editable: editable,
    );

    setUp(() {
      apps = MockApplicationRepository();
      formFor = null;
      when(() => apps.submittedApplication('k1')).thenAnswer((_) async => const Success(_answers));
    });

    test('yanıtlar ve sağlık notu düzenleme formunun başlangıç değeri olur', () async {
      final vm = build();
      await vm.load();
      expect(vm.initialValues(), {'OKUL': 'Okul A', 'soru:q1': 'HAYIR', 'SAGLIK_NOTU': 'Astım'});
      expect(vm.canEdit, isTrue);
      expect(build(editable: false).canEdit, isFalse);
      final fields = await vm.editFields();
      expect(formFor, 'p1');
      expect(fields.dataOrNull?.single.key, 'OKUL');
    });

    test('yanıt yoksa boş; sunucu null döndürürse boş', () async {
      when(() => apps.submittedApplication('k1')).thenAnswer((_) async => const Success(null));
      final vm = build();
      await vm.load();
      expect(vm.state, isA<ViewEmpty<SubmittedApplication>>());
    });

    test('kaydet: boş değer gönderilmez, değerler kırpılır, başarıda yeniden yüklenir', () async {
      when(() => apps.updateApplication(any(), any())).thenAnswer((_) async => const Success(null));
      final vm = build();
      await vm.load();
      final error = await vm.save({'OKUL': ' Okul B ', 'soru:q1': 'EVET', 'SAGLIK_NOTU': ''});
      expect(error, isNull);
      verify(() => apps.updateApplication('k1', {'OKUL': 'Okul B', 'soru:q1': 'EVET'})).called(1);
      verify(() => apps.submittedApplication('k1')).called(2);
      expect(vm.saving, isFalse);
    });

    test('kaydet 422: hata döner, veri korunur', () async {
      const e = ValidationException(code: 'kayit.basvuru_suresi_gecti');
      when(() => apps.updateApplication(any(), any())).thenAnswer((_) async => const Failure(e));
      final vm = build();
      await vm.load();
      expect(await vm.save({'OKUL': 'x'}), e);
      expect(vm.state.dataOrNull, _answers);
    });
  });

  group('Sepette gönderdiklerin', () {
    late MockCartRepository cart;
    setUp(() => cart = MockCartRepository());

    test('yanıtlar ve onaylar birlikte; biri düşerse diğeri gösterilir', () async {
      when(() => cart.itemApplication('crt-1')).thenAnswer((_) async => const Success(_answers));
      when(() => cart.itemConsents('crt-1')).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = CartItemSentViewModel(cart, 'crt-1');
      await vm.load();
      expect(vm.state.dataOrNull?.answers, _answers);
      expect(vm.state.dataOrNull?.consents, isEmpty);
    });

    test('ikisi de düşerse hata; ikisi de boşsa boş', () async {
      when(() => cart.itemApplication('crt-1')).thenAnswer((_) async => const Failure(NetworkException()));
      when(() => cart.itemConsents('crt-1')).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = CartItemSentViewModel(cart, 'crt-1');
      await vm.load();
      expect(vm.state, isA<ViewError<CartItemSent>>());

      final empty = CartItemSentViewModel(MockCartRepository(), 'crt-1');
      await empty.load();
      expect(empty.state, isA<ViewEmpty<CartItemSent>>());
    });
  });

  group('İptal önizleme', () {
    test('önizleme döner; alınamazsa null (düz onay)', () async {
      final apps = MockApplicationRepository();
      final vm = ApplicationsViewModel(apps, payment: MockPaymentLauncher());
      const preview = CancelPreview(registrationId: 'k1', paid: 400, needsApproval: true, refundMethod: 'PARA');
      when(() => apps.cancelPreview('k1')).thenAnswer((_) async => const Success(preview));
      expect(await vm.cancelPreview('k1'), preview);
      when(() => apps.cancelPreview('k1')).thenAnswer((_) async => const Failure(NetworkException()));
      expect(await vm.cancelPreview('k1'), isNull);
    });
  });

  group('Başvuru formu: uygunluk, ön doldurma, kapalı kayıt', () {
    late MockFacilityRepository facility;
    late MockCartRepository cart;

    const evening = ApplicationGroup(id: 'g-aksam', name: 'Akşam', days: [2, 4], start: '17:00', end: '18:30', left: 3);
    const saturday = ApplicationGroup(id: 'g-cmt', name: 'Cumartesi', days: [6], start: '10:00', end: '11:30', left: 3);
    const program = ProgramApplication(
      programId: 'prg-1',
      title: 'Yüzme',
      left: 3,
      groups: [evening, saturday],
      fields: [ApplicationField(key: 'OKUL', label: 'Okul', maxLength: 80)],
      participants: [kSelf, kChild],
    );

    ApplicationFormViewModel build() => ApplicationFormViewModel(
      facility,
      cart,
      _MockEventRepository(),
      applications: MockApplicationRepository(),
      payment: MockPaymentLauncher(),
      args: const ApplicationFormArgs(programId: 'prg-1'),
      now: () => kNow,
    );

    setUpAll(() {
      registerFallbackValue(const ApplicationSubmission(programId: '', participantId: ''));
      registerPaymentFallback();
    });

    setUp(() {
      facility = MockFacilityRepository();
      cart = MockCartRepository();
      when(() => facility.programApplication(any())).thenAnswer((_) async => const Success(program));
      when(
        () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
      ).thenAnswer((_) async => const Failure(NotFoundException()));
      when(
        () => cart.precheck(
          programId: any(named: 'programId'),
          participantId: any(named: 'participantId'),
          groupId: any(named: 'groupId'),
          sessionId: any(named: 'sessionId'),
        ),
      ).thenAnswer((_) async => const Success(Precheck()));
      when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(), deadline: null)));
      when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([]));
    });

    test('uygun olmayan grup seçilemez, seçiliyse kalkar; çocuğa geçince yeniden sorulur', () async {
      when(() => facility.groupAvailability('prg-1', childId: 'chd-deniz')).thenAnswer(
        (_) async => const Success([GroupAvailability(groupId: 'g-cmt', available: false, message: 'Yaş uygun değil')]),
      );
      final vm = build();
      await vm.load();
      vm.selectGroup('g-cmt');
      expect(vm.group?.id, 'g-cmt');

      vm.selectParticipant('chd-deniz');
      await pumpEventQueue();
      expect(vm.groupUnavailable('g-cmt')?.message, 'Yaş uygun değil');
      expect(vm.group, isNull, reason: 'uygun olmayan seçim kalkar');
      vm.selectGroup('g-cmt');
      expect(vm.group, isNull);
      vm.selectGroup('g-aksam');
      expect(vm.group?.id, 'g-aksam');
    });

    test('öneriler boş alanı doldurur ve not gösterilir; elle değişince not kalkar', () async {
      when(() => facility.applicationSuggestions()).thenAnswer((_) async => const Success({'OKUL': 'Okul A'}));
      final vm = build();
      await vm.load();
      expect(vm.answer('OKUL'), 'Okul A');
      expect(vm.showsPrefillNote, isTrue);
      expect(vm.prefillVersion, greaterThan(0));
      vm.setAnswer('OKUL', 'Okul B');
      expect(vm.showsPrefillNote, isFalse);
    });

    test('422 kayit_kapali: gönderim kapanır, kod saklanır', () async {
      when(() => cart.hold(any())).thenAnswer(
        (_) async => const Failure(ValidationException(code: 'program.kayit_kapali', extras: {'ayrinti': 'SATIS_BITTI'})),
      );
      final vm = build();
      await vm.load();
      vm.selectGroup('g-aksam');
      await vm.submit();
      expect(vm.closedCode, RegistrationCode.salesEnded);
      expect(vm.blocked, isTrue);
      expect(vm.canSubmit, isFalse);
    });
  });
}
