import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view_model/event_detail_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/application_assist.dart';
import 'package:bbb_genclik_kulubu_app/features/services/registration_refresher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/session/view_model/session_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

class _MockEventRepository extends Mock implements EventRepository {}

/// Kayıt durumu (`kayitDurumu`), geri sayım sonrası yeniden çekme, 422 kodları ve başvuru ön doldurma.
void main() {
  final now = DateTime(2026, 10, 16, 12);
  Future<void> noDelay(Duration _) async {}

  RegistrationStatus waiting(Duration left) => RegistrationStatus(code: RegistrationCode.notYetOpen, opensAt: now.add(left));
  const open = RegistrationStatus(code: RegistrationCode.open);

  group('RegistrationStatus', () {
    test('başvurulabilirlik: açık + dolu değil; bekleme listesi; sayaç yalnız açılış zamanıyla', () {
      expect(open.canApply, isTrue);
      expect(open.copyWith(occupancy: Occupancy.full).canApply, isFalse);
      expect(open.copyWith(occupancy: Occupancy.waitlist).waitlistOnly, isTrue);
      expect(waiting(const Duration(minutes: 5)).counting, isTrue);
      expect(const RegistrationStatus(code: RegistrationCode.notYetOpen).counting, isFalse);
      expect(const RegistrationStatus(code: RegistrationCode.salesEnded).canApply, isFalse);
    });
  });

  group('registrationCodeOf', () {
    test('422 kayit_kapali ayrinti → kod; davetli; başka hata null', () {
      AppException e(String code, [String? detail]) => ValidationException(code: code, extras: {'ayrinti': ?detail});
      expect(registrationCodeOf(e('program.kayit_kapali', 'HENUZ_BASLAMADI')), RegistrationCode.notYetOpen);
      expect(registrationCodeOf(e('program.kayit_kapali', 'SATIS_BITTI')), RegistrationCode.salesEnded);
      expect(registrationCodeOf(e('program.kayit_kapali', 'PROGRAM_BASLADI')), RegistrationCode.programStarted);
      expect(registrationCodeOf(e('program.kayit_kapali')), RegistrationCode.closed);
      expect(registrationCodeOf(e('program.davetli')), RegistrationCode.invited);
      expect(registrationCodeOf(e('kontenjan.dolu')), isNull);
      expect(registrationCodeOf(null), isNull);
    });
  });

  group('RegistrationRefresher', () {
    RegistrationRefresher<RegistrationStatus> build(Future<ApiResult<RegistrationStatus>> Function() fetch, {int maxRounds = 20}) =>
        RegistrationRefresher<RegistrationStatus>(
          fetch: fetch,
          statusOf: (s) => s,
          withStatus: (_, s) => s,
          now: () => now,
          delay: noDelay,
          maxRounds: maxRounds,
        );

    test('açıldıysa yeni veri döner', () async {
      final r = build(() async => const Success(open));
      expect((await r.onZero())?.code, RegistrationCode.open);
      expect(r.exhausted, isFalse);
    });

    test('hâlâ açılmadıysa kalan en az 3 sn ile yeniden sayılır', () async {
      final r = build(() async => Success(waiting(Duration.zero)));
      final s = await r.onZero();
      expect(s?.code, RegistrationCode.notYetOpen);
      expect(s?.opensAt, now.add(const Duration(seconds: 3)));
      final later = await build(() async => Success(waiting(const Duration(seconds: 40)))).onZero();
      expect(later?.opensAt, now.add(const Duration(seconds: 40)));
    });

    test('istek düşerse 5 kez yeniden dener, olmazsa tükenir; reset yeniden açar', () async {
      var calls = 0;
      final r = build(() async {
        calls++;
        return const Failure(NetworkException());
      });
      expect(await r.onZero(), isNull);
      expect(calls, 6);
      expect(r.exhausted, isTrue);
      expect(await r.onZero(), isNull);
      expect(calls, 6, reason: 'tükendikten sonra istek yok');
      r.reset();
      expect(r.exhausted, isFalse);
    });

    test('tur sınırı aşılınca tükenir', () async {
      final r = build(() async => Success(waiting(const Duration(seconds: 5))), maxRounds: 2);
      await r.onZero();
      await r.onZero();
      expect(await r.onZero(), isNull);
      expect(r.exhausted, isTrue);
    });
  });

  group('Etkinlik detayı CTA', () {
    late _MockEventRepository repo;
    EventDetail detail(RegistrationStatus? r) => EventDetail(
      id: 'p1',
      title: 'Kurs',
      categoryId: 'c',
      categoryLabel: 'C',
      startsAt: DateTime(2026, 11, 1, 10),
      capacity: 20,
      attendeeCount: 5,
      registration: r,
    );

    setUp(() => repo = _MockEventRepository());

    Future<EventDetailViewModel> loaded(RegistrationStatus? r) async {
      when(() => repo.detail('p1')).thenAnswer((_) async => Success(detail(r)));
      final vm = EventDetailViewModel(repo, 'p1', clock: () => now, delay: noDelay);
      await vm.load();
      return vm;
    }

    test('kayıt kodları CTA\'ya çevrilir; doluluk kodu kapasiteden önce gelir', () async {
      expect((await loaded(waiting(const Duration(hours: 1)))).cta, EventCta.notYetOpen);
      expect((await loaded(const RegistrationStatus(code: RegistrationCode.salesEnded))).cta, EventCta.salesEnded);
      expect((await loaded(const RegistrationStatus(code: RegistrationCode.programStarted))).cta, EventCta.started);
      expect((await loaded(const RegistrationStatus(code: RegistrationCode.invited))).cta, EventCta.invited);
      expect((await loaded(const RegistrationStatus(code: RegistrationCode.closed))).cta, EventCta.closed);
      expect((await loaded(open)).cta, EventCta.apply);
      expect((await loaded(open.copyWith(occupancy: Occupancy.full))).cta, EventCta.full);
      expect((await loaded(open.copyWith(occupancy: Occupancy.waitlist))).cta, EventCta.waitlist);
      expect((await loaded(null)).cta, EventCta.apply, reason: 'kod yoksa eski davranış');
    });

    test('sayaç sıfırı: detay yeniden çekilir, açıldıysa true ve CTA başvuru olur', () async {
      final vm = await loaded(waiting(const Duration(seconds: 1)));
      when(() => repo.detail('p1')).thenAnswer((_) async => Success(detail(open)));
      expect(await vm.registrationTick(), isTrue);
      expect(vm.cta, EventCta.apply);
      verify(() => repo.detail('p1')).called(2);
    });

    test('denemeler tükenince "yenile" görünür; yenile sayaçları sıfırlar', () async {
      final vm = await loaded(waiting(const Duration(seconds: 1)));
      when(() => repo.detail('p1')).thenAnswer((_) async => const Failure(NetworkException()));
      expect(await vm.registrationTick(), isFalse);
      expect(vm.registrationExhausted, isTrue);
      when(() => repo.detail('p1')).thenAnswer((_) async => Success(detail(open)));
      await vm.refreshRegistration();
      expect(vm.registrationExhausted, isFalse);
      expect(vm.cta, EventCta.apply);
    });
  });

  group('Seans ekranı', () {
    late MockFacilityRepository repo;

    setUpAll(() => registerFallbackValue(DateTime(2026)));
    setUp(() => repo = MockFacilityRepository());

    Future<SessionViewModel> loaded({RegistrationStatus? registration, RegistrationCode? closedBy}) async {
      final week = sessionWeek(
        slots: [slot('s-sat-14', DateTime(2026, 10, 17, 14)).copyWith(closedBy: closedBy)],
      ).copyWith(registration: registration);
      when(() => repo.sessions(any(), from: any(named: 'from'), to: any(named: 'to'))).thenAnswer((_) async => Success(week));
      final vm = SessionViewModel(repo, itemId: 'itm-fethiye-gunluk', now: () => kNow, pollInterval: null, delay: noDelay);
      await vm.load();
      return vm;
    }

    test('programKayitKodu olan seans "satışta değil" hücresi; seçilemez', () async {
      final vm = await loaded(closedBy: RegistrationCode.notYetOpen);
      final sat = vm.days[5];
      final s = vm.slotAt(sat.date, 14 * 60);
      expect(vm.kindOf(s, sat), CellKind.notOnSale);
      vm.select(s!, sat);
      expect(vm.selectedSlot, isNull);
    });

    test('program kaydı açık değilse satın al kapalı; açık ya da bilinmiyorsa eski davranış', () async {
      final closed = await loaded(registration: const RegistrationStatus(code: RegistrationCode.salesEnded));
      expect(closed.registrationBlocks, isTrue);
      final sat = closed.days[5];
      closed.select(closed.slotAt(sat.date, 14 * 60)!, sat);
      expect(closed.canAdd, isFalse);

      final unknown = await loaded();
      expect(unknown.registrationBlocks, isFalse);
      final ok = await loaded(registration: open);
      expect(ok.registrationBlocks, isFalse);
      expect(ok.kindOf(ok.slotAt(ok.days[5].date, 14 * 60), ok.days[5]), CellKind.open);
    });
  });

  group('ApplicationAssist', () {
    test('ön doldurma: boş ya da önceki öneriyi taşıyan alan dolar, kişinin yazdığına dokunulmaz', () {
      final answers = {'OKUL': '', 'VELI_ADI': 'Elle yazdım', 'VELI_TELEFONU': '05551112233'};
      final applied = ApplicationAssist.merge(
        answers,
        const ['OKUL', 'VELI_ADI', 'VELI_TELEFONU'],
        previous: const {'VELI_TELEFONU': '05551112233'},
        next: const {'OKUL': 'Atatürk İlkokulu', 'VELI_ADI': 'Ayşe', 'VELI_TELEFONU': '05559998877'},
      );
      expect(answers, {'OKUL': 'Atatürk İlkokulu', 'VELI_ADI': 'Elle yazdım', 'VELI_TELEFONU': '05559998877'});
      expect(applied.keys, ['OKUL', 'VELI_TELEFONU']);
    });

    test('katılımcı değişince yeni öneri yoksa önceki öneri silinir', () {
      final answers = {'OKUL': 'Atatürk İlkokulu'};
      ApplicationAssist.merge(answers, const ['OKUL'], previous: const {'OKUL': 'Atatürk İlkokulu'}, next: const {});
      expect(answers.containsKey('OKUL'), isFalse);
    });

    test('çocuk için cocukId gider; uygun olmayan grup ve neden döner', () async {
      final repo = MockFacilityRepository();
      when(() => repo.groupAvailability('p1', childId: 'chd-deniz')).thenAnswer(
        (_) async => const Success([
          GroupAvailability(groupId: 'g1'),
          GroupAvailability(groupId: 'g2', available: false, message: 'Yaş uygun değil'),
        ]),
      );
      when(() => repo.applicationSuggestions(childId: 'chd-deniz')).thenAnswer((_) async => const Success({'OKUL': 'Okul A'}));
      final assist = ApplicationAssist(repo, 'p1');
      final answers = <String, String>{};
      expect(await assist.loadGroups(kChild), isTrue);
      await assist.loadSuggestions(kChild, answers, const ['OKUL']);
      expect(assist.availabilityFor('chd-deniz')?['g1']?.available, isTrue);
      expect(assist.availabilityFor('chd-deniz')?['g2']?.message, 'Yaş uygun değil');
      expect(answers['OKUL'], 'Okul A');
      expect(assist.isSuggested('OKUL', 'Okul A'), isTrue);

      await assist.loadGroups(kSelf);
      await assist.loadSuggestions(kSelf, answers, const ['OKUL']);
      verify(() => repo.groupAvailability('p1')).called(1);
      verify(() => repo.applicationSuggestions()).called(1);
    });
  });
}
