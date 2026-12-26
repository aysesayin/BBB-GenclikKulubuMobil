import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/apply_models.dart';
import 'package:bbb_genclik_kulubu_app/features/services/selection/view_model/program_selection_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/session/view_model/session_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../svc_fixtures.dart';

const _evening = ApplicationGroup(id: 'g-aksam', name: 'Akşam', days: [2, 4], start: '17:00', end: '18:30', left: 3);
const _saturday = ApplicationGroup(id: 'g-cmt', name: 'Cumartesi', days: [6], start: '10:00', end: '11:30', waitlistOpen: true);
const _full = ApplicationGroup(id: 'g-dolu', name: 'Dolu', days: [1], start: '09:00', end: '10:00');
const _late = ApplicationGroup(id: 'g-gec', name: 'Geç', days: [3], start: '19:00', end: '20:00', left: 2);
const _program = ProgramApplication(programId: 'prg-1', left: 3, groups: [_evening, _saturday], participants: [kSelf, kChild]);

DiscountPreview _preview(num price, num off, {String code = DiscountLine.staffCode}) => DiscountPreview(
  listPrice: price,
  totalDiscount: off,
  finalPrice: price - off,
  lines: [DiscountLine(code: code, amount: off)],
);

void main() {
  late MockFacilityRepository facility;
  late MockCartRepository cart;

  setUpAll(() => registerFallbackValue(DateTime(2026)));

  setUp(() {
    facility = MockFacilityRepository();
    cart = MockCartRepository();
  });

  void stubProgram(ProgramApplication p) => when(() => facility.programApplication(any())).thenAnswer((_) async => Success(p));

  void stubDiscount(Future<ApiResult<DiscountPreview>> Function(String? childId, num amount) answer) => when(
    () => cart.discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')),
  ).thenAnswer((i) => answer(i.namedArguments[#childId] as String?, i.namedArguments[#amount] as num));

  Future<ProgramSelectionViewModel> open(
    ProgramApplication program, {
    num price = 0,
    bool guest = false,
    bool staffOnly = false,
    SessionViewModel? sessions,
  }) async {
    stubProgram(program);
    final vm = ProgramSelectionViewModel(
      facility,
      cart,
      programId: 'prg-1',
      price: price,
      guest: guest,
      staffOnly: staffOnly,
      sessions: sessions,
    );
    addTearDown(() {
      if (!vm.isDisposed) vm.dispose();
    });
    await vm.load();
    await pumpEventQueue();
    return vm;
  }

  group('kişi ve grup', () {
    test('kendisi seçili gelir; grup seçilmeden taşınmaz, seçilince kişi, grup ve ücret başvuruya gider', () async {
      final vm = await open(_program, price: 500);
      expect(vm.participant?.id, 'usr-demo');
      expect((vm.needsChoice, vm.canContinue, vm.args(), vm.showMissing), (true, true, null, false));
      vm.revealMissing();
      expect(vm.showMissing, isTrue);
      vm.selectGroup('g-aksam');
      expect(vm.showMissing, isFalse);
      final args = vm.args()!;
      expect((args.programId, args.participantId, args.groupId, args.price), ('prg-1', 'usr-demo', 'g-aksam', 500));
      expect((args.source, args.waitlistMode), (ApplySource.event, false));
    });

    test('tek grup kendiliğinden seçilir; dolu ve yedeği açık grupta bekleme kipi, yedeği kapalı grup seçilemez', () async {
      final single = await open(_program.copyWith(groups: const [_evening]));
      expect(single.group?.id, 'g-aksam');

      final vm = await open(_program.copyWith(groups: const [_evening, _saturday, _full]));
      vm.selectGroup('g-dolu');
      expect(vm.group, isNull);
      vm.selectGroup('g-cmt');
      expect((vm.full, vm.waitlistOpen, vm.args()!.waitlistMode), (true, true, true));
    });

    test('kaydolunabilen gruplar başta, sonra yedek listesi, en sonda dolu; çocuğa uymayan sona gider, seçim kalkar', () async {
      when(() => facility.groupAvailability('prg-1', childId: 'chd-deniz')).thenAnswer(
        (_) async => const Success([GroupAvailability(groupId: 'g-aksam', available: false, message: 'Yaş uygun değil')]),
      );
      final vm = await open(_program.copyWith(groups: const [_full, _saturday, _evening, _late]));
      expect(vm.orderedGroups.map((g) => g.id), ['g-aksam', 'g-gec', 'g-cmt', 'g-dolu']);
      vm.selectGroup('g-aksam');
      vm.selectParticipant('chd-deniz');
      await pumpEventQueue();
      expect(vm.orderedGroups.map((g) => g.id), ['g-gec', 'g-cmt', 'g-dolu', 'g-aksam']);
      expect(vm.groupUnavailable('g-aksam')?.message, 'Yaş uygun değil');
      expect(vm.group, isNull, reason: 'uygun olmayan seçim kalkar');
      vm.selectGroup('g-aksam');
      expect(vm.group, isNull);
    });

    test('uzun listede ilk 8 grup; "Tümünü göster" hepsini açar', () async {
      final vm = await open(
        _program.copyWith(groups: [for (var i = 0; i < 10; i++) _evening.copyWith(id: 'g$i')]),
      );
      expect(vm.shownGroups, hasLength(8));
      vm.showAllGroups();
      expect(vm.shownGroups, hasLength(10));
    });

    test('misafirde kişi yok: gruplara bakılır, seçim taşınmaz', () async {
      final vm = await open(_program, guest: true);
      expect(vm.participants, isEmpty);
      expect((vm.participant, vm.groups.length), (null, 2));
      vm.selectGroup('g-aksam');
      expect(vm.args(), isNull);
    });
  });

  group('kilit', () {
    test('yaşı uymayan kişi seçilebilir ama kilitlenir; çocuğa geçince açılır', () async {
      final vm = await open(_program.copyWith(groups: const [_evening], minAge: 6, maxAge: 12));
      final lock = vm.lock!;
      expect((lock.fit, lock.min, lock.max), (AgeFit.tooOld, 6, 12));
      expect((vm.group, vm.canContinue, vm.args()), (null, false, null));
      vm.selectParticipant('chd-deniz');
      await pumpEventQueue();
      expect((vm.lock, vm.canContinue, vm.args()?.participantId), (null, true, 'chd-deniz'));
    });

    test('seanslar yalnız erkeklere: kadın için kilit; sunucunun seans kararı da sayılır', () async {
      const men = ApplicationGroup(id: 'g-e', name: 'Erkek', gender: Gender.male, left: 4);
      const women = ApplicationGroup(id: 'g-k', name: 'Kadın', gender: Gender.female, left: 4);
      final local = await open(_program.copyWith(groups: const [men], participants: const [kSelf]));
      expect(local.lock?.reason, NoGroupReason.menOnly);

      when(() => facility.groupAvailability(any(), childId: any(named: 'childId'))).thenAnswer(
        (_) async => const Success([
          GroupAvailability(groupId: 'g-e', available: false),
          GroupAvailability(groupId: 'g-k', available: false),
        ]),
      );
      final server = await open(_program.copyWith(groups: const [men, women], participants: const [kSelf]));
      expect(server.lock?.fit, AgeFit.noGroup);
    });

    test('eklenen çocuk listeye gelir ve seçilir', () async {
      final vm = await open(_program.copyWith(minAge: 6, maxAge: 12, participants: const [kSelf]));
      expect((vm.lock != null, vm.hasChildren), (true, false));
      stubProgram(_program.copyWith(minAge: 6, maxAge: 12));
      expect((await vm.childAdded(null))?.id, 'chd-deniz');
      expect((vm.participant?.id, vm.lock), ('chd-deniz', null));
    });

    test('personele özel: hedef kitlede olmayan kişide kayıt yok, uygun kişide açık', () async {
      when(() => facility.programConditions('prg-1', participantId: 'usr-demo')).thenAnswer(
        (_) async => const Success(
          ProgramConditions(
            items: [ConditionItem(id: 'k', type: ConditionItem.audienceType, required: true, status: ConditionStatus.missing)],
          ),
        ),
      );
      final vm = await open(_program.copyWith(groups: const [_evening]), staffOnly: true);
      expect((vm.outsideAudience, vm.canContinue), (true, false));
      vm.selectParticipant('chd-deniz');
      await pumpEventQueue();
      expect((vm.outsideAudience, vm.canContinue), (false, true));
    });
  });

  group('indirim önizlemesi', () {
    test('kendisi ve çocuk için ayrı sorulur; tutar sunucunun nihai fiyatı', () async {
      stubDiscount((child, amount) async => Success(_preview(amount, child == null ? 200 : 100)));
      final vm = await open(_program.copyWith(groups: const []), price: 1000);
      expect((vm.fee, vm.finalFee), (1000, 800));
      vm.selectParticipant('chd-deniz');
      expect((vm.discount, vm.finalFee), (null, 1000), reason: 'önceki kişinin indirimi gösterilmez');
      await pumpEventQueue();
      expect(vm.finalFee, 900);
      verify(() => cart.discountPreview(programId: 'prg-1', amount: 1000)).called(1);
      verify(() => cart.discountPreview(programId: 'prg-1', amount: 1000, childId: 'chd-deniz')).called(1);
    });

    test('geç gelen eski kişinin yanıtı yenisini ezmez', () async {
      final own = Completer<ApiResult<DiscountPreview>>();
      stubDiscount((child, amount) => child == null ? own.future : Future.value(Success(_preview(amount, 100))));
      final vm = await open(_program.copyWith(groups: const []), price: 1000);
      vm.selectParticipant('chd-deniz');
      await pumpEventQueue();
      own.complete(Success(_preview(1000, 500)));
      await pumpEventQueue();
      expect(vm.finalFee, 900);
    });

    test('hata, muafiyet ve ücretsiz programda indirimsiz ücret; kilitli kişiye sorulmaz', () async {
      stubDiscount((_, _) async => const Failure(ForbiddenException()));
      expect((await open(_program.copyWith(groups: const []), price: 1000)).finalFee, 1000);

      stubDiscount((_, amount) async => Success(_preview(amount, 200)));
      when(
        () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
      ).thenAnswer((_) async => const Success(ProgramConditions(feeExemption: 'engelli')));
      expect((await open(_program.copyWith(groups: const []), price: 1000)).discount, isNull);

      clearInteractions(cart);
      await open(_program.copyWith(groups: const []));
      await open(_program.copyWith(groups: const [], maxAge: 12), price: 1000);
      verifyNever(
        () => cart.discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')),
      );
    });

    test('taze yanıtla ücret değişirse yeniden sorulur', () async {
      stubDiscount((_, amount) async => Success(_preview(amount, 100)));
      final vm = await open(_program.copyWith(groups: const []), price: 1000);
      vm.price = 1200;
      await pumpEventQueue();
      expect(vm.finalFee, 1100);
    });

    test('yüzde sunucunun tutarından, en çok bir ondalık', () {
      final p = _preview(300, 100);
      expect(p.percentOf(p.lines.single), 33.3);
      final whole = _preview(1000, 200, code: DiscountLine.siblingCode);
      expect((whole.percentOf(whole.lines.single), whole.lines.single.isSibling, whole.applies), (20, true, true));
      expect(DiscountPreview.none.applies, isFalse);
    });
  });

  test('seansla satılan program: kişi takvime geçer, seans seçilince seansın ücreti, indirimi ve kimliği taşınır', () async {
    when(
      () => facility.sessions(any(), from: any(named: 'from'), to: any(named: 'to')),
    ).thenAnswer((_) async => Success(sessionWeek(swim: false)));
    stubDiscount((_, amount) async => Success(_preview(amount, 25)));
    final sessions = SessionViewModel(facility, itemId: 'prg-1', cart: cart, now: () => kNow, pollInterval: null);
    final vm = await open(_program.copyWith(sessionSale: true), sessions: sessions);
    expect((vm.sessionSale, vm.groups.length, vm.needsChoice), (true, 0, true));
    vm.selectParticipant('chd-deniz');
    expect(sessions.participant?.id, 'chd-deniz');

    final slot = sessions.state.dataOrNull!.slots.firstWhere((s) => s.id == 's-sat-14');
    sessions.select(slot, sessions.days.firstWhere((d) => d.date.day == 17));
    await pumpEventQueue();
    expect((vm.slot?.id, vm.fee, vm.finalFee), ('s-sat-14', 100, 75));
    final args = vm.args()!;
    expect((args.source, args.sessionId, args.participantId, args.price), (ApplySource.session, 's-sat-14', 'chd-deniz', 100));
    expect((args.slotStart, args.slotEnd), (slot.start, slot.end));

    vm.dispose();
    expect(sessions.isDisposed, isTrue);
  });
}
