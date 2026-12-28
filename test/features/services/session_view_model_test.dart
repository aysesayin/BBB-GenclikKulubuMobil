import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/features/services/session/view_model/session_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

void main() {
  // Canlı kontenjan yoklaması uygulama yaşam döngüsünü dinler.
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockFacilityRepository repo;
  late FakeClock clock;

  SessionViewModel build() => SessionViewModel(repo, itemId: 'itm-fethiye-gunluk', now: clock.call, pollInterval: null);

  void stubWeek(SessionWeek w) => when(
    () => repo.sessions(
      any(),
      from: any(named: 'from'),
      to: any(named: 'to'),
    ),
  ).thenAnswer((_) async => Success(w));

  void stubWaitlist(ApiResult<WaitlistResult> r) =>
      when(() => repo.joinWaitlist(any(), sessionId: any(named: 'sessionId'))).thenAnswer((_) async => r);


  setUpAll(() => registerFallbackValue(DateTime(2026)));

  setUp(() {
    repo = MockFacilityRepository();
    clock = FakeClock(kNow);
    stubWeek(sessionWeek());
  });

  group('adresle gelen program adı (slug)', () {
    test('ilk yüklemede bir kez kimliğe çevrilir; takvim, başvuru ve yenileme kimlikle gider', () async {
      var calls = 0;
      final vm = SessionViewModel(
        repo,
        itemId: 'yetiskin-yuzme-kursu',
        resolveId: (slug) async {
          calls++;
          return slug == 'yetiskin-yuzme-kursu' ? const Success('p-guid') : const Failure(NotFoundException());
        },
        now: clock.call,
        pollInterval: null,
      );
      await vm.load();
      await vm.load();
      expect(vm.itemId, 'p-guid');
      expect(calls, 1);
      verify(() => repo.sessions('p-guid', from: any(named: 'from'), to: any(named: 'to'))).called(2);
      verifyNever(() => repo.sessions('yetiskin-yuzme-kursu', from: any(named: 'from'), to: any(named: 'to')));
    });

    test('çevrilemezse hata gösterilir, takvim istenmez; yeniden denemede çeviri tekrarlanır', () async {
      ApiResult<String> answer = const Failure(NotFoundException());
      final vm = SessionViewModel(
        repo,
        itemId: 'yok',
        resolveId: (_) async => answer,
        now: clock.call,
        pollInterval: null,
      );
      await vm.load();
      expect(vm.state, isA<ViewError<SessionWeek>>().having((s) => s.error, 'error', isA<NotFoundException>()));
      verifyNever(() => repo.sessions(any(), from: any(named: 'from'), to: any(named: 'to')));
      answer = const Success('p-guid');
      await vm.load();
      expect(vm.state.dataOrNull, isNotNull);
      expect(vm.itemId, 'p-guid');
    });

    test('bağlantı yokken çevrilemezse "bulunamadı" değil bağlantı hatası gösterilir', () async {
      final vm = SessionViewModel(
        repo,
        itemId: 'yetiskin-yuzme-kursu',
        resolveId: (_) async => const Failure(NetworkException()),
        now: clock.call,
        pollInterval: null,
      );
      await vm.load();
      expect(vm.state, isA<ViewError<SessionWeek>>().having((s) => s.error, 'error', isA<NetworkException>()));
      verifyNever(() => repo.sessions(any(), from: any(named: 'from'), to: any(named: 'to')));
    });
  });

  group('ızgara', () {
    test('hafta pazartesiden başlar, 7 gün ve sıralı saat satırları', () async {
      final vm = build();
      await vm.load();
      expect(vm.weekStart, DateTime(2026, 10, 12));
      expect(vm.days, hasLength(7));
      expect(vm.rowMinutes, [8 * 60, 10 * 60, 14 * 60, 18 * 60]);
      verify(() => repo.sessions('itm-fethiye-gunluk', from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18))).called(1);
    });

    test('hücre türleri: tatil, iptal, dolu, geçmiş, açık', () async {
      final vm = build();
      await vm.load();
      final days = vm.days;
      expect(vm.kindOf(vm.slotAt(days[3].date, 600), days[3]), CellKind.holiday);
      expect(vm.kindOf(vm.slotAt(days[2].date, 840), days[2]), CellKind.cancelled);
      expect(vm.kindOf(vm.slotAt(days[5].date, 600), days[5]), CellKind.full);
      expect(vm.kindOf(vm.slotAt(days[0].date, 480), days[0]), CellKind.past);
      expect(vm.kindOf(vm.slotAt(days[4].date, 1080), days[4]), CellKind.open);
      expect(vm.kindOf(null, days[1]), CellKind.empty);
      expect(vm.isToday(days[4].date), isTrue);
    });

    test('dolu / geçmiş seans seçilemez', () async {
      final vm = build();
      await vm.load();
      final sat = vm.days[5];
      vm.select(vm.slotAt(sat.date, 600)!, sat);
      expect(vm.selectedSlot, isNull);
      final mon = vm.days[0];
      vm.select(vm.slotAt(mon.date, 480)!, mon);
      expect(vm.selectedSlot, isNull);
    });

    test('önceki hafta bugünden geriye gidemez; sonraki hafta yeni istek atar', () async {
      final vm = build();
      await vm.load();
      expect(vm.canGoPrev, isFalse);
      await vm.nextWeek();
      expect(vm.weekStart, DateTime(2026, 10, 19));
      expect(vm.canGoPrev, isTrue);
      await vm.prevWeek();
      expect(vm.weekStart, DateTime(2026, 10, 12));
    });
  });

  group('kurallar', () {
    test('cinsiyet uyuşmazlığı hücreyi kilitler: seçilemez, neden döner', () async {
      final vm = build();
      await vm.load();
      final sat = vm.days[5];
      final male = vm.slotAt(sat.date, 1080)!; // Bay seansı, katılımcı kadın
      expect(vm.kindOf(male, sat), CellKind.ineligible);
      expect(vm.ineligibilityOf(male)?.kind, RuleIssueKind.gender);
      vm.select(male, sat);
      expect(vm.selectedSlot, isNull);
      expect(vm.canAdd, isFalse);
      // Çocuk (erkek) seçilince aynı hücre açılır.
      vm.selectParticipant('chd-deniz');
      expect(vm.kindOf(male, sat), CellKind.open);
    });

    test('profil yaş/cinsiyeti (viewerAge/viewerGender) "kendim" için katılımcı kaydını geçersiz kılar', () async {
      stubWeek(sessionWeek().copyWith(viewerAge: 19, viewerGender: Gender.male));
      final vm = build();
      await vm.load();
      final sat = vm.days[5];
      expect(vm.kindOf(vm.slotAt(sat.date, 1080)!, sat), CellKind.open); // Bay seansı artık uygun
      final fri = vm.days[4];
      expect(vm.kindOf(vm.slotAt(fri.date, 1080)!, fri), CellKind.ineligible); // Bayan seansı kilitli
      vm.selectParticipant('chd-deniz'); // çocukta profil değeri kullanılmaz
      expect(vm.kindOf(vm.slotAt(fri.date, 1080)!, fri), CellKind.ineligible);
      expect(vm.ineligibilityOf(vm.slotAt(fri.date, 1080)!)?.kind, RuleIssueKind.gender);
    });

    test('katılımcı değişince kilitlenen seçim temizlenir', () async {
      final vm = build();
      await vm.load();
      final fri = vm.days[4];
      vm.select(vm.slotAt(fri.date, 1080)!, fri); // Bayan seansı, kadın katılımcı
      expect(vm.selectedSlot, isNotNull);
      vm.selectParticipant('chd-deniz'); // erkek çocuk → uygun değil
      expect(vm.selectedSlot, isNull);
    });

    test('yüzme onayı seans ekranında istenmez (başvuru bilgileri ekranına taşındı)', () async {
      final vm = build();
      await vm.load();
      final fri = vm.days[4];
      expect(vm.canAdd, isFalse);
      vm.select(vm.slotAt(fri.date, 1080)!, fri);
      expect(vm.issues, isEmpty);
      expect(vm.canAdd, isTrue);
    });

    test('çocuk katılımcıda veli uyarısı (bilgi), yaş altı engeller', () {
      const rules = ItemRules(ageRules: AgeRules(minAge: 6, guardianUntil: 15, permissionUntil: 17));
      final s = slot('x', DateTime(2026, 10, 16, 18));
      expect(evaluateRules(rules: rules, participant: kChild, slot: s).single, const RuleIssue(RuleIssueKind.guardian, min: 6, max: 15));
      expect(evaluateRules(rules: rules, participant: kChild.copyWith(age: 16), slot: s).single.kind, RuleIssueKind.permission);
      final young = evaluateRules(rules: rules, participant: kChild.copyWith(age: 5), slot: s).single;
      expect(young.kind, RuleIssueKind.minAge);
      expect(young.blocking, isTrue);
      expect(evaluateRules(rules: rules.copyWith(maxAge: 15), participant: kSelf, slot: s).single.kind, RuleIssueKind.maxAge);
      expect(evaluateRules(rules: rules, participant: kSelf, slot: s), isEmpty);

      // Bebek (0 yaş): programın kendi aralığı genel 6 yaş sınırından önce gelir; aralığı yoksa genel sınır.
      final baby = kChild.copyWith(age: 0);
      const guardian = RuleIssue(RuleIssueKind.guardian, max: 15);
      expect(evaluateRules(rules: rules.copyWith(minAge: 0, maxAge: 3), participant: baby, slot: s).single, guardian);
      expect(evaluateRules(rules: rules.copyWith(maxAge: 3), participant: baby, slot: s).single, guardian);
      expect(evaluateRules(rules: rules, participant: baby, slot: s).single.kind, RuleIssueKind.minAge);
      // Yaşı bilinmiyorsa yaş kuralı uygulanmaz.
      expect(evaluateRules(rules: rules, participant: kChild.copyWith(age: null), slot: s), isEmpty);
    });

    test('katılımcı değişince kurallar yeniden hesaplanır', () async {
      final vm = build();
      await vm.load();
      final sat = vm.days[5];
      vm.select(vm.slotAt(sat.date, 840)!, sat); // karma seans
      expect(vm.issues, isEmpty);
      vm.selectParticipant('chd-deniz');
      expect(vm.selectedSlot, isNotNull);
      expect(vm.issues.map((i) => i.kind), [RuleIssueKind.guardian]);
    });
  });

  group('bekleme listesi', () {
    test('dolu seans → POST waitlist, sıra hücrede tutulur', () async {
      stubWaitlist(const Success(WaitlistResult(position: 3)));
      final vm = build();
      await vm.load();
      final sat = vm.days[5];
      final full = vm.slotAt(sat.date, 600)!;
      expect(vm.kindOf(full, sat), CellKind.full);
      expect(vm.waitlistPositionOf(full.id), isNull);
      expect(await vm.joinWaitlist(full), 3);
      expect(vm.waitlistPositionOf(full.id), 3);
      expect(vm.joiningWaitlist, isFalse);
      verify(() => repo.joinWaitlist('itm-fethiye-gunluk', sessionId: 's-sat-10-full')).called(1);
    });

    test('açık ya da uygun olmayan seans bekleme listesine alınmaz', () async {
      stubWaitlist(const Success(WaitlistResult(position: 1)));
      final vm = build();
      await vm.load();
      expect(await vm.joinWaitlist(vm.slotAt(vm.days[4].date, 1080)!), isNull); // açık
      stubWeek(sessionWeek(slots: [slot('m-full', DateTime(2026, 10, 17, 18), gender: Gender.male, booked: 60)]));
      await vm.load();
      expect(await vm.joinWaitlist(vm.slotAt(vm.days[5].date, 1080)!), isNull); // dolu ama cinsiyet uymuyor
      verifyNever(() => repo.joinWaitlist(any(), sessionId: any(named: 'sessionId')));
    });

    test('sunucu hatası takeError ile döner', () async {
      stubWaitlist(const Failure(NetworkException()));
      final vm = build();
      await vm.load();
      final sat = vm.days[5];
      expect(await vm.joinWaitlist(vm.slotAt(sat.date, 600)!), isNull);
      expect(vm.takeError(), isA<NetworkException>());
    });
  });

  group('Kolay Mod gün gezinme', () {
    test('bugünden başlar, geriye gitmez, hafta sonunda sonraki haftaya geçer', () async {
      final vm = build();
      await vm.load();
      expect(vm.focusDay, DateTime(2026, 10, 16));
      expect(vm.canGoPrevDay, isFalse);
      expect(vm.slotsOn(vm.focusDay).map((s) => s.id), ['s-fri-18-f']);
      await vm.prevDay();
      expect(vm.focusDay, DateTime(2026, 10, 16));
      await vm.nextDay();
      await vm.nextDay();
      expect(vm.focusDay, DateTime(2026, 10, 18));
      await vm.nextDay();
      expect(vm.weekStart, DateTime(2026, 10, 19));
      expect(vm.focusDay, DateTime(2026, 10, 19));
      await vm.prevDay();
      expect(vm.weekStart, DateTime(2026, 10, 12));
      expect(vm.focusDay, DateTime(2026, 10, 18));
    });
  });

  group('seans sırası ve ilk gün (mobil-program-kayit §5)', () {
    // kNow: Cuma 16 Ekim 12:00; kendisi kadın, çocuk erkek.
    final onlyLater = [
      slot('fri-m', DateTime(2026, 10, 16, 18), gender: Gender.male),
      slot('sat-full', DateTime(2026, 10, 17, 10), booked: 60),
      slot('sun-open', DateTime(2026, 10, 18, 14)),
    ];

    test('kişinin seçebileceği seansı olan ilk günle açılır; kişi değişince o kişiye göre', () async {
      stubWeek(sessionWeek(slots: onlyLater));
      final vm = build();
      await vm.load();
      expect(vm.focusDay, DateTime(2026, 10, 18));
      vm.selectParticipant('chd-deniz');
      expect(vm.focusDay, DateTime(2026, 10, 16));
    });

    test('bekleme listesi açık dolu seans da seçilebilir sayılır', () async {
      stubWeek(sessionWeek(slots: [onlyLater[0], onlyLater[1].copyWith(waitlistOpen: true), onlyLater[2]]));
      final vm = build();
      await vm.load();
      expect(vm.focusDay, DateTime(2026, 10, 17));
    });

    test('günü kullanıcı seçtiyse kişi değişince ya da yeniden yüklenince gün değişmez', () async {
      stubWeek(sessionWeek(slots: onlyLater));
      final vm = build();
      await vm.load();
      await vm.prevDay();
      expect(vm.focusDay, DateTime(2026, 10, 17));
      vm.selectParticipant('chd-deniz');
      await vm.load();
      expect(vm.focusDay, DateTime(2026, 10, 17));
    });

    test('seçilebilir seans yoksa ilk gün (bugün)', () async {
      stubWeek(sessionWeek(slots: [onlyLater[0], onlyLater[1]]));
      final vm = build();
      await vm.load();
      expect(vm.focusDay, DateTime(2026, 10, 16));
      expect(vm.firstSelectableDay, isNull);
    });

    test('günün seansları: hemen kaydolunan başta, bekleme listesi sonra, seçilemeyen sonda; aynı öncelikte saat', () async {
      stubWeek(
        sessionWeek(
          slots: [
            slot('12-open', DateTime(2026, 10, 17, 12)),
            slot('10-full', DateTime(2026, 10, 17, 10), booked: 60),
            slot('09-men', DateTime(2026, 10, 17, 9), gender: Gender.male),
            slot('08-wait', DateTime(2026, 10, 17, 8), booked: 60).copyWith(waitlistOpen: true),
            slot('11-open', DateTime(2026, 10, 17, 11)),
          ],
        ),
      );
      final vm = build();
      await vm.load();
      final sat = DateTime(2026, 10, 17);
      expect(vm.slotsOn(sat).map((s) => s.id), ['11-open', '12-open', '08-wait', '09-men', '10-full']);
      vm.selectParticipant('chd-deniz');
      expect(vm.slotsOn(sat).map((s) => s.id), ['09-men', '11-open', '12-open', '08-wait', '10-full']);
    });
  });

  group('başvuru bilgileri ekranına geçiş', () {
    test('seçim yoksa parametre yok; seçimle program, katılımcı, seans ve başlangıç taşınır', () async {
      final vm = build();
      await vm.load();
      expect(vm.applicationArgs(), isNull);
      final fri = vm.days[4];
      final s = vm.slotAt(fri.date, 1080)!;
      vm.select(s, fri);
      final args = vm.applicationArgs()!;
      expect(args.programId, 'itm-fethiye-gunluk');
      expect(args.participantId, 'usr-demo');
      expect(args.sessionId, 's-fri-18-f');
      expect(args.slotStart, s.start);
      expect(args.waitlistMode, isFalse);
    });

    test('dolu seans → bekleme kipinde açılır', () async {
      final vm = build();
      await vm.load();
      final args = vm.waitlistArgs(slot('s-dolu', DateTime(2026, 10, 16, 18), booked: 60));
      expect(args.waitlistMode, isTrue);
      expect(args.sessionId, 's-dolu');
    });
  });

  group('canlı kontenjan yoklaması', () {
    late SessionViewModel vm;
    var notified = 0;

    /// Yoklama yalnız takvimi ister ([FacilityRepository.sessionCalendar]); haftanın tamamı ilk yüklemede gelir.
    void stubCalendar(Future<ApiResult<SessionCalendar>> Function() answer) => when(
      () => repo.sessionCalendar(any(), from: any(named: 'from'), to: any(named: 'to')),
    ).thenAnswer((_) => answer());

    ApiResult<SessionCalendar> calendarOf(SessionWeek w) => Success((days: w.days, slots: w.slots));

    setUp(() async {
      // Aralık uzun: gerçek sayaç testte hiç dolmaz; süre sahte saatle ilerletilir.
      stubCalendar(() async => calendarOf(sessionWeek()));
      vm = SessionViewModel(repo, itemId: 'itm-fethiye-gunluk', now: clock.call, pollInterval: const Duration(hours: 1));
      await vm.load();
      notified = 0;
      vm.addListener(() => notified++);
      clearInteractions(repo);
    });

    tearDown(() => vm.dispose());

    /// Üstteki sayfa [away] sonra kapanır (seans ekranı yeniden en üstte).
    Future<void> returnAfter(Duration away) async {
      vm.setVisible(false);
      clock.advance(away);
      vm.setVisible(true);
      await Future<void>.delayed(Duration.zero);
    }

    test('üstte başka sayfa varken durur; dönünce süre dolduysa hemen yenilenir, dolmadıysa beklenir', () async {
      expect(vm.polling, isTrue);
      vm.setVisible(false);
      expect(vm.polling, isFalse);
      await returnAfter(const Duration(minutes: 10));
      expect(vm.polling, isTrue);
      verifyNever(() => repo.sessionCalendar(any(), from: any(named: 'from'), to: any(named: 'to')));

      await returnAfter(const Duration(hours: 2));
      verify(() => repo.sessionCalendar('itm-fethiye-gunluk', from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 18))).called(1);
      // Program, katılımcılar ve fiyat yeniden istenmez.
      verifyNever(() => repo.sessions(any(), from: any(named: 'from'), to: any(named: 'to')));
    });

    test('değişmeyen hafta bildirim göndermez; seçili seans dolunca seçim düşer, tek bildirim', () async {
      stubCalendar(() async => calendarOf(sessionWeek())); // her yanıt yeni ama eşit liste
      await returnAfter(const Duration(hours: 2));
      expect(notified, 0);

      final fri = vm.days[4];
      vm.select(vm.slotAt(fri.date, 1080)!, fri);
      notified = 0;
      final participants = vm.participants;
      stubCalendar(
        () async => calendarOf(sessionWeek(slots: [slot('s-fri-18-f', DateTime(2026, 10, 16, 18), gender: Gender.female, booked: 60)])),
      );
      await returnAfter(const Duration(hours: 2));
      expect(notified, 1);
      expect(vm.participants, participants, reason: 'takvim dışındaki alanlar ilk yüklemeden kalır');
      expect(vm.selectedSlot, isNull);
      expect(vm.kindOf(vm.slotAt(fri.date, 1080), fri), CellKind.full); // hücre dizini yeni veriyle kuruldu
      expect(vm.slotAt(vm.days[5].date, 600), isNull);
    });

    test('yanıt gelmeden hafta değişirse eski haftanın verisi yazılmaz', () async {
      final gate = Completer<ApiResult<SessionCalendar>>();
      stubCalendar(() => gate.future);
      stubWeek(sessionWeek(slots: const []));
      await returnAfter(const Duration(hours: 2)); // yoklama yanıtı bekliyor
      await vm.nextWeek();
      gate.complete(calendarOf(sessionWeek()));
      await Future<void>.delayed(Duration.zero);
      expect(vm.weekStart, DateTime(2026, 10, 19));
      expect(vm.state.dataOrNull?.slots, isEmpty);
    });
  });
}
