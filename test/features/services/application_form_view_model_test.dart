import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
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

const _health = ConditionItem(
  id: 'k-saglik',
  type: 'SAGLIK_BEYANI',
  required: true,
  title: 'Sağlık beyanı',
  status: ConditionStatus.missing,
  declarations: [ConditionDeclaration(code: 'SAGLIK_BEYANI')],
);

const _parent = ConditionItem(
  id: 'k-veli',
  type: 'VELI_IZNI',
  required: true,
  title: 'Veli izni',
  status: ConditionStatus.missing,
  declarations: [ConditionDeclaration(code: 'REFAKATCI')],
  documentType: 'VELI_IZIN_BELGESI',
  declarationReplacesDocument: true,
  action: 'belge-yukle:VELI_IZIN_BELGESI',
);

/// Çocuğun şartları: yaş sağlanıyor, veli izni (eşlik beyanı ya da belge), sağlık beyanı, isteğe bağlı yüzme beyanı.
const _childConditions = ProgramConditions(
  age: 9,
  items: [
    ConditionItem(id: 'k-yas', type: 'YAS_ARALIGI', required: true, title: '6–12 yaş', status: ConditionStatus.met),
    _parent,
    _health,
    ConditionItem(
      id: 'k-beceri',
      type: 'BECERI_BEYANI',
      title: 'Yüzme bilme beyanı',
      status: ConditionStatus.missing,
      declarations: [ConditionDeclaration(code: 'YUZME_BILEN')],
    ),
  ],
  parentFee: 0,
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

  void stubConditions(ApiResult<ProgramConditions> Function(String participantId) answer) => when(
    () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
  ).thenAnswer((i) async => answer(i.namedArguments[#participantId] as String));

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

  setUpAll(() {
    registerFallbackValue(const ApplicationSubmission(programId: '', participantId: ''));
    registerPaymentFallback();
  });

  setUp(() {
    facility = MockFacilityRepository();
    cart = MockCartRepository();
    events = _MockEventRepository();
    applications = MockApplicationRepository();
    payment = MockPaymentLauncher();
    stubProgram(_program);
    stubPrecheck(const Precheck());
    // Varsayılan: şart ucu yok (eski sunucu) → sabit beyan kutuları.
    stubConditions((_) => const Failure(NotFoundException()));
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
      await pumpEventQueue();
      expect(vm.showParentConsent, isTrue);
      s = vm.submission;
      expect(s.participantId, 'chd-deniz');
      expect(s.parentConsent, isTrue);
    });
  });

  group('katılım şartları', () {
    test('çocuğun şartları yüklenir; sabit kutular kalkar; zorunlu beyanlar işaretlenince gönderilir', () async {
      stubConditions((_) => const Success(_childConditions));
      final vm = build(const ApplicationFormArgs(programId: 'prg-1', participantId: 'chd-deniz'));
      await vm.load();
      verify(() => facility.programConditions('prg-1', participantId: 'chd-deniz', child: true)).called(1);
      expect(vm.conditions?.parentRegistration, isTrue);
      expect((vm.legacyDeclarations, vm.requiresSwim, vm.showParentConsent), (false, false, false));
      expect(vm.documentOwnerId, 'chd-deniz');
      vm
        ..setAnswer('VELI_TELEFONU', '05550000000')
        ..setAnswer('soru:q1', 'HAYIR')
        ..setConsent('m-kvkk', value: true)
        ..selectGroup('g-aksam');
      await pumpEventQueue();
      expect(vm.missing.swim, isFalse, reason: 'yüzme beyanı artık şartlardan ve isteğe bağlı');
      expect(vm.missing.declarations, ['Veli izni', 'Sağlık beyanı']);
      expect(vm.canSubmit, isFalse);

      vm.setDeclaration('REFAKATCI', value: true);
      expect(vm.conditionMet(_parent), isTrue, reason: 'eşlik beyanı belgenin yerine geçer');
      expect(vm.missing.declarations, ['Sağlık beyanı']);
      vm
        ..setDeclaration('SAGLIK_BEYANI', value: true)
        ..setDeclaration('BILINMEYEN', value: true);
      expect(vm.declared('BILINMEYEN'), isFalse, reason: 'şartın tanımadığı kod tutulmaz');
      expect(vm.canSubmit, isTrue);

      final s = vm.submission;
      expect(s.declarations, {'REFAKATCI', 'SAGLIK_BEYANI'});
      expect((s.health, s.parentConsent, s.swimConfirmed), (false, false, false));
    });

    test('katılımcı değişince beyanlar sıfırlanır, kendisi için çocuksuz istenir; yüklenirken gönderilemez', () async {
      stubConditions((who) => Success(who == 'chd-deniz' ? _childConditions : const ProgramConditions(items: [_health])));
      final vm = build(const ApplicationFormArgs(programId: 'prg-1', participantId: 'chd-deniz'));
      await vm.load();
      fill(vm);
      vm
        ..selectGroup('g-aksam')
        ..setDeclaration('REFAKATCI', value: true)
        ..setDeclaration('SAGLIK_BEYANI', value: true);
      await pumpEventQueue();
      expect(vm.canSubmit, isTrue);

      vm.selectParticipant('usr-demo');
      expect((vm.conditionsLoading, vm.legacyDeclarations, vm.canSubmit), (true, false, false));
      expect(vm.declared('SAGLIK_BEYANI'), isFalse);
      await pumpEventQueue();
      verify(() => facility.programConditions('prg-1', participantId: 'usr-demo')).called(1);
      expect(vm.conditions?.items.single.id, 'k-saglik');
      expect(vm.documentOwnerId, isNull);
      expect(vm.missing.declarations, ['Sağlık beyanı']);
    });

    test('geç gelen eski katılımcı yanıtı yenisini ezmez', () async {
      final answers = <String, Completer<ApiResult<ProgramConditions>>>{};
      when(
        () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
      ).thenAnswer((i) => (answers[i.namedArguments[#participantId] as String] = Completer()).future);
      final vm = build(const ApplicationFormArgs(programId: 'prg-1', participantId: 'chd-deniz'));
      unawaited(vm.load());
      await pumpEventQueue();
      vm.selectParticipant('usr-demo');
      answers['usr-demo']!.complete(const Success(ProgramConditions()));
      await pumpEventQueue();
      answers['chd-deniz']!.complete(const Success(_childConditions));
      await pumpEventQueue();
      expect(vm.conditions?.items, isEmpty);
      expect(vm.conditionsLoading, isFalse);
    });

    test('şart ucu yoksa sabit kutular; Belgelerim dönüşü (recheck) beyanları korur, durumu yeniler', () async {
      final vm = build(const ApplicationFormArgs(programId: 'prg-1', participantId: 'chd-deniz'));
      await vm.load();
      expect((vm.legacyDeclarations, vm.requiresSwim, vm.showParentConsent), (true, true, true));
      vm.setDeclaration('REFAKATCI', value: true);
      expect(vm.submission.declarations, isEmpty);

      stubConditions((_) => const Success(_childConditions));
      await vm.recheck();
      vm.setDeclaration('SAGLIK_BEYANI', value: true);
      stubConditions((_) => Success(_childConditions.copyWith(items: [_parent.copyWith(status: ConditionStatus.met), _health])));
      await vm.recheck();
      expect(vm.declared('SAGLIK_BEYANI'), isTrue);
      expect(vm.conditions?.items.first.status, ConditionStatus.met);
      expect(vm.missing.declarations, isEmpty);
      verify(
        () => cart.precheck(
          programId: any(named: 'programId'),
          participantId: any(named: 'participantId'),
          groupId: any(named: 'groupId'),
          sessionId: any(named: 'sessionId'),
        ),
      ).called(3);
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
        when(() => applications.pay('kyt-1')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'kyt-1', amount: 50)));
        final vm = build(const ApplicationFormArgs(programId: 'prg-1', source: ApplySource.event));
        await vm.load();
        return vm;
      }

      test('ödeme tamamlandı → applied', () async {
        final vm = await ready();
        when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.success));
        final o = await vm.submit();
        expect(o.event?.status, 'applied');
        expect(o.event?.message, isNull, reason: 'yer ayırma bilgisi ödeme sonrası gösterilmez');
        verify(() => applications.pay('kyt-1')).called(1);
        final request = verify(() => payment.pay(captureAny())).captured.single as PaymentRequest;
        expect((request.registrationId, request.amount), ('kyt-1', 50));
      });

      test('banka reddetti → paymentFailed + gerekçe; vazgeçti → paymentPending, ayırma bilgisi kalır', () async {
        final vm = await ready();
        when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.failed, message: 'Reddedildi', closed: true));
        final declined = (await vm.submit()).event;
        expect((declined?.status, declined?.message), ('paymentFailed', 'Reddedildi'));

        when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.cancelled));
        final left = (await vm.submit()).event;
        expect((left?.status, left?.message), ('paymentPending', 'Yer 15 dk ayrıldı'));
      });

      test('sonuç gelmedi → paymentProcessing; açılamadı → paymentPending + sunucu gerekçesi', () async {
        final vm = await ready();
        when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.pending));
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
