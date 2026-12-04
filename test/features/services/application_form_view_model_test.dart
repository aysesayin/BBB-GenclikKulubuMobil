import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/application_form_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

class _MockEventRepository extends Mock implements EventRepository {}

const _evening = ApplicationGroup(id: 'g-aksam', name: 'Sal-Per Akşam', days: [2, 4], start: '17:00', end: '18:30', left: 3);
const _saturday = ApplicationGroup(id: 'g-cmt', name: 'Cumartesi', days: [6], start: '10:00', end: '11:30', waitlistOpen: true);

const _program = ProgramApplication(
  programId: 'prg-1',
  title: 'Yüzme Kursu',
  facilityName: 'Mihraplı',
  left: 3,
  requiresSwimConfirmation: true,
  groups: [_evening, _saturday],
  fields: [
    ApplicationField(key: 'VELI_TELEFONU', label: 'Veli telefonu', required: true, maxLength: 15),
    ApplicationField(key: 'soru:q1', label: 'Alerji?', required: true, type: ApplicationFieldType.yesNo),
    ApplicationField(key: 'soru:q2', label: 'Not', maxLength: 500),
  ],
  consents: [
    ApplicationConsent(id: 'm-kvkk', title: 'KVKK', body: 'metin', required: true, hash: 'h1'),
    ApplicationConsent(id: 'm-foto', title: 'Fotoğraf', hash: 'h2'),
  ],
  participants: [kSelf, kChild],
);

void main() {
  late MockFacilityRepository facility;
  late MockCartRepository cart;
  late _MockEventRepository events;
  late MockApplicationRepository applications;
  late MockPaymentLauncher payment;

  ApplicationFormViewModel build(ApplicationFormArgs args) =>
      ApplicationFormViewModel(facility, cart, events, applications: applications, payment: payment, args: args, now: () => kNow);

  void stubProgram(ProgramApplication p) => when(() => facility.programApplication(any())).thenAnswer((_) async => Success(p));

  void stubPrecheck(Precheck p) => when(
    () => cart.precheck(
      programId: any(named: 'programId'),
      participantId: any(named: 'participantId'),
      groupId: any(named: 'groupId'),
      sessionId: any(named: 'sessionId'),
    ),
  ).thenAnswer((_) async => Success(p));

  /// Bütün zorunlu bilgileri doldurur.
  void fill(ApplicationFormViewModel vm) {
    vm
      ..setAnswer('VELI_TELEFONU', ' 05550000000 ')
      ..setAnswer('soru:q1', 'HAYIR')
      ..setConsent('m-kvkk', value: true)
      ..setSwimConfirmed(value: true);
  }

  setUpAll(() => registerFallbackValue(const ApplicationSubmission(programId: '', participantId: '')));

  setUp(() {
    facility = MockFacilityRepository();
    cart = MockCartRepository();
    events = _MockEventRepository();
    applications = MockApplicationRepository();
    payment = MockPaymentLauncher();
    stubProgram(_program);
    stubPrecheck(const Precheck());
    when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(), deadline: null)));
  });

  group('yükleme', () {
    test('seans ekranının katılımcısı ve seansın gün/saatine uyan grup önceden seçilir; ön denetim çağrılır', () async {
      final vm = build(ApplicationFormArgs(programId: 'prg-1', participantId: 'chd-deniz', slotStart: DateTime(2026, 10, 15, 17)));
      await vm.load();
      expect(vm.participant?.id, 'chd-deniz');
      expect(vm.group?.id, 'g-aksam'); // Perşembe 17:00
      verify(() => cart.precheck(programId: 'prg-1', participantId: 'chd-deniz', groupId: 'g-aksam')).called(1);
    });

    test('SEANS modeli: seçilen seans ön denetime ve yer tutmaya gider; dönemlikte gitmez', () async {
      final args = ApplicationFormArgs(programId: 'prg-1', participantId: 'chd-deniz', sessionId: 'ses-1', slotStart: DateTime(2026, 10, 15, 17));
      stubProgram(_program.copyWith(sessionSale: true));
      final seans = build(args);
      await seans.load();
      verify(() => cart.precheck(programId: 'prg-1', participantId: 'chd-deniz', groupId: 'g-aksam', sessionId: 'ses-1')).called(1);
      expect((seans.submission.sessionId, seans.submission.sessionSale), ('ses-1', true));

      stubProgram(_program);
      final term = build(args);
      await term.load();
      verify(() => cart.precheck(programId: 'prg-1', participantId: 'chd-deniz', groupId: 'g-aksam')).called(1);
      expect(term.submission.sessionSale, isFalse);
    });

    test('tek grup otomatik seçilir; seans yoksa çoklu grupta seçim kullanıcıya kalır', () async {
      stubProgram(_program.copyWith(groups: const [_evening]));
      final single = build(const ApplicationFormArgs(programId: 'prg-1'));
      await single.load();
      expect(single.group?.id, 'g-aksam');
      expect(single.participant?.id, 'usr-demo');

      stubProgram(_program);
      final multi = build(const ApplicationFormArgs(programId: 'prg-1'));
      await multi.load();
      expect(multi.group, isNull);
      expect(multi.missing.group, isTrue);
    });

    test('sepette kalem varsa bırakılacakları listeler', () async {
      when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(items: [kCartItem]), deadline: null)));
      final vm = build(const ApplicationFormArgs(programId: 'prg-1'));
      await vm.load();
      expect(vm.replacedCartItems.single.title, 'Bayan Günlük Giriş');
    });
  });

  group('gönderim kapısı', () {
    test('zorunlu alan, onay, yüzme beyanı ve grup tamamlanınca gönderilebilir', () async {
      final vm = build(const ApplicationFormArgs(programId: 'prg-1'));
      await vm.load();
      expect(vm.canSubmit, isFalse);
      expect(vm.missing.fields, ['Veli telefonu', 'Alerji?']);
      expect(vm.missing.consents, ['KVKK']);
      expect(vm.missing.swim, isTrue);
      fill(vm);
      expect(vm.canSubmit, isFalse);
      vm.selectGroup('g-aksam');
      expect(vm.missing.isEmpty, isTrue);
      expect(vm.canSubmit, isTrue);
    });

    test('azami uzunluk uygulanır', () async {
      final vm = build(const ApplicationFormArgs(programId: 'prg-1'));
      await vm.load();
      vm.setAnswer('VELI_TELEFONU', '05550000000123456789');
      expect(vm.answer('VELI_TELEFONU'), '055500000001234');
    });

    test('dolu grup + bekleme açık: kutu işaretlenmeden gönderilemez; işaretlenince bekleme listesine yazılır', () async {
      final vm = build(const ApplicationFormArgs(programId: 'prg-1'));
      await vm.load();
      fill(vm);
      vm.selectGroup('g-cmt');
      expect(vm.isFull, isTrue);
      expect(vm.waitlistConsent, isFalse, reason: 'varsayılan işaretsiz');
      expect(vm.missing.waitlist, isTrue);
      expect(vm.canSubmit, isFalse);
      vm.setWaitlistConsent(value: true);
      expect(vm.willWaitlist, isTrue);
      expect(vm.canSubmit, isTrue);
      expect(vm.submission.waitlistConsent, isTrue);

      vm.selectGroup('g-aksam'); // boş grup: kutu işaretli kalsa da normal yer tutulur
      expect(vm.willWaitlist, isFalse);
      expect(vm.submission.waitlistConsent, isFalse);
    });

    test('"Bekleme listesine gir"den gelindiyse kutu işaretli; bekleme kapalı doluda gönderim yok', () async {
      final vm = build(ApplicationFormArgs(programId: 'prg-1', slotStart: DateTime(2026, 10, 17, 10), waitlistMode: true));
      await vm.load();
      expect(vm.group?.id, 'g-cmt');
      expect(vm.waitlistConsent, isTrue);

      stubProgram(_program.copyWith(groups: const [], left: 0, waitlistOpen: false));
      final closed = build(const ApplicationFormArgs(programId: 'prg-1'));
      await closed.load();
      fill(closed);
      expect(closed.isFull, isTrue);
      expect(closed.blocked, isTrue);
      expect(closed.canSubmit, isFalse);
    });

    test('ön denetim engeli gönderimi kapatır; uyarı kapatmaz', () async {
      stubPrecheck(const Precheck(block: PrecheckItem(code: 'kayit.mukerrer', message: 'Zaten kayıtlısın.')));
      final vm = build(const ApplicationFormArgs(programId: 'prg-1'));
      await vm.load();
      fill(vm);
      vm.selectGroup('g-aksam');
      await pumpEventQueue();
      expect(vm.precheck?.block?.message, 'Zaten kayıtlısın.');
      expect(vm.canSubmit, isFalse);

      stubPrecheck(const Precheck(warnings: [PrecheckItem(code: 'kayit.yakin_saat', message: 'Yakın saat')]));
      vm.selectParticipant('chd-deniz');
      await pumpEventQueue();
      expect(vm.precheck?.block, isNull);
      expect(vm.canSubmit, isTrue);
    });
  });

  group('gönderilen bilgiler', () {
    test('yanıtlar kırpılır, boşlar atılır; yalnız işaretli onaylar hash ile; veli izni yalnız 18 yaş altı', () async {
      final vm = build(const ApplicationFormArgs(programId: 'prg-1', sessionId: 's-1'));
      await vm.load();
      fill(vm);
      vm
        ..selectGroup('g-aksam')
        ..setAnswer('soru:q2', '   ')
        ..setHealth(value: true)
        ..setParentConsent(value: true);
      expect(vm.showParentConsent, isFalse); // kendisi 19 yaşında
      var s = vm.submission;
      expect(s.programId, 'prg-1');
      expect(s.sessionId, 's-1');
      expect(s.groupId, 'g-aksam');
      expect(s.answers, {'VELI_TELEFONU': '05550000000', 'soru:q1': 'HAYIR'});
      expect(s.consents, {'m-kvkk': 'h1'});
      expect((s.health, s.parentConsent, s.swimConfirmed), (true, false, true));

      vm.selectParticipant('chd-deniz');
      expect(vm.showParentConsent, isTrue);
      s = vm.submission;
      expect(s.participantId, 'chd-deniz');
      expect(s.parentConsent, isTrue);
    });
  });

  group('gönderim', () {
    test('seans: sepete yer tutulur', () async {
      when(() => cart.hold(any())).thenAnswer((_) async => const Success(CartHold(cartItemId: 'crt-1')));
      final vm = build(const ApplicationFormArgs(programId: 'prg-1'));
      await vm.load();
      fill(vm);
      vm.selectGroup('g-aksam');
      final o = await vm.submit();
      expect(o.kind, ApplyOutcomeKind.held);
      expect(o.hold?.cartItemId, 'crt-1');
      expect(verify(() => cart.hold(captureAny())).captured.single, vm.submission);
    });

    test('422: hata gösterilir, doldurulanlar korunur, ön denetim yenilenir', () async {
      when(() => cart.hold(any())).thenAnswer((_) async => const Failure(ValidationException(serverMessage: 'Onay metni değişti')));
      final vm = build(const ApplicationFormArgs(programId: 'prg-1'));
      await vm.load();
      fill(vm);
      vm.selectGroup('g-aksam');
      clearInteractions(cart);
      final o = await vm.submit();
      expect(o.kind, ApplyOutcomeKind.failed);
      expect(vm.submitError?.serverMessage, 'Onay metni değişti');
      expect(vm.answer('VELI_TELEFONU'), ' 05550000000 ');
      expect(vm.consentChecked('m-kvkk'), isTrue);
      expect(vm.submitting, isFalse);
      verify(() => cart.precheck(programId: 'prg-1', participantId: 'usr-demo', groupId: 'g-aksam')).called(1);
    });

    test('etkinlik: yer tut + onayla tek çağrıda; yeniden denemede aynı Idempotency-Key', () async {
      when(() => events.apply(any(), idempotencyKey: any(named: 'idempotencyKey'))).thenAnswer((_) async => const Failure(NetworkException()));
      stubProgram(_program.copyWith(groups: const [], requiresSwimConfirmation: false, fields: const [], consents: const []));
      final vm = build(const ApplicationFormArgs(programId: 'prg-1', source: ApplySource.event));
      await vm.load();
      expect(vm.canSubmit, isTrue, reason: 'form ve onay yoksa ekran tek bakışta geçilir');
      await vm.submit();
      when(() => events.apply(any(), idempotencyKey: any(named: 'idempotencyKey')))
          .thenAnswer((_) async => const Success(EventApplyResult(status: 'waitlisted')));
      final o = await vm.submit();
      expect(o.kind, ApplyOutcomeKind.eventDone);
      expect(o.event?.status, 'waitlisted');
      final keys = verify(() => events.apply(any(), idempotencyKey: captureAny(named: 'idempotencyKey'))).captured;
      expect(keys, hasLength(2));
      expect(keys.first, keys.last);
      verifyNever(() => cart.hold(any()));
      verifyNever(() => applications.pay(any()));
    });

    group('ücretli etkinlik: kayıt ödeme bekliyorsa ödeme hemen başlar', () {
      Future<ApplicationFormViewModel> ready() async {
        stubProgram(_program.copyWith(groups: const [], requiresSwimConfirmation: false, fields: const [], consents: const []));
        when(() => events.apply(any(), idempotencyKey: any(named: 'idempotencyKey'))).thenAnswer(
          (_) async => const Success(EventApplyResult(status: 'paymentPending', registrationId: 'kyt-1', message: 'Yer 15 dk ayrıldı')),
        );
        when(() => applications.pay('kyt-1')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'o1', paymentUrl: 'https://pos/3d')));
        final vm = build(const ApplicationFormArgs(programId: 'prg-1', source: ApplySource.event));
        await vm.load();
        return vm;
      }

      test('ödeme tamamlandı → applied', () async {
        final vm = await ready();
        when(() => payment.open('https://pos/3d')).thenAnswer((_) async => PaymentOutcome.success);
        final o = await vm.submit();
        expect(o.event?.status, 'applied');
        expect(o.event?.message, isNull, reason: 'yer ayırma bilgisi ödeme sonrası gösterilmez');
        verify(() => applications.pay('kyt-1')).called(1);
      });

      test('sonuç gelmedi → paymentProcessing; açılamadı → paymentPending + sunucu gerekçesi', () async {
        final vm = await ready();
        when(() => payment.open(any())).thenAnswer((_) async => PaymentOutcome.pending);
        expect((await vm.submit()).event?.status, 'paymentProcessing');

        when(() => applications.pay('kyt-1')).thenAnswer(
          (_) async => const Success(CheckoutResult(orderId: 'kyt-1', status: CheckoutStatus.failed, message: 'POS yanıt vermedi')),
        );
        final failed = (await vm.submit()).event;
        expect(failed?.status, 'paymentPending');
        expect(failed?.message, 'POS yanıt vermedi');
        expect(failed?.registrationId, 'kyt-1');
      });
    });
  });
}
