// Program sayfasının gün şeridi (site `GunlukSeansSeridi`): bugünden sabit gün aralığı, gün kartı durumları, gün seçimi.
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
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

  setUpAll(() => registerFallbackValue(DateTime(2026)));

  setUp(() {
    repo = MockFacilityRepository();
    clock = FakeClock(kNow); // Cuma 16 Ekim 2026, 12:00
  });

  SessionViewModel build(SessionRange range) =>
      SessionViewModel(repo, itemId: 'p1', now: clock.call, pollInterval: null, range: range);

  void stub({List<SessionDay> days = const [], List<SessionSlot> slots = const []}) => when(
    () => repo.sessions(any(), from: any(named: 'from'), to: any(named: 'to')),
  ).thenAnswer((_) async => Success(sessionWeek(swim: false, days: days, slots: slots)));

  DateTime oct(int day, [int hour = 0]) => DateTime(2026, 10, day, hour);

  group('aralık', () {
    test('bugünden ufuk kadar ileri, programın bitişini geçmez', () {
      expect(
        SessionViewModel.saleRange(starts: DateTime(2026, 9), ends: DateTime(2027), horizon: 14, now: kNow),
        (first: oct(16), last: oct(30)),
      );
      expect(SessionViewModel.saleRange(starts: DateTime(2026, 9), ends: oct(20, 22), horizon: 14, now: kNow).last, oct(20));
    });

    test('ileri tarihte başlayan program ilk gününden başlar', () {
      expect(
        SessionViewModel.saleRange(starts: DateTime(2026, 11, 2, 9), ends: null, horizon: 7, now: kNow),
        (first: DateTime(2026, 11, 2), last: DateTime(2026, 11, 9)),
      );
    });

    test('bitmiş program: aralık boş, takvim istenmez', () async {
      final range = SessionViewModel.saleRange(starts: oct(1), ends: oct(10), horizon: 14, now: kNow);
      expect(range.isEmpty, isTrue);
      final vm = build(range);
      await vm.load();
      expect(vm.rangeDays, isEmpty);
      expect(vm.noSaleDays, isTrue);
      expect(vm.state, isA<ViewSuccess<SessionWeek>>());
      verifyNever(() => repo.sessions(any(), from: any(named: 'from'), to: any(named: 'to')));
    });

    test('aralık tek istekte alınır, hafta gezinme kapalı', () async {
      stub();
      final vm = build((first: oct(16), last: oct(22)));
      await vm.load();
      verify(() => repo.sessions('p1', from: oct(16), to: oct(22))).called(1);
      expect(vm.rangeDays, [for (var d = 16; d <= 22; d++) oct(d)]);
      expect(vm.canGoPrev, isFalse);
      expect(vm.noSaleDays, isFalse);
      await vm.nextWeek();
      expect(vm.weekStart, oct(16));
      verifyNever(() => repo.sessions('p1', from: oct(23), to: any(named: 'to')));
    });
  });

  test('31 günden uzun satış ufku: pencere pencere istenir, sonraki pencere ilk uygun günüyle açılır', () async {
    final range = SessionViewModel.saleRange(starts: DateTime(2026, 9), ends: null, horizon: 45, now: kNow);
    expect(range.last, DateTime(2026, 11, 30));
    stub(
      days: [SessionDay(date: DateTime(2026, 11, 16)), SessionDay(date: DateTime(2026, 11, 20))],
      slots: [slot('ileri', DateTime(2026, 11, 20, 10))],
    );
    final vm = build(range);
    await vm.load();
    verify(() => repo.sessions('p1', from: oct(16), to: DateTime(2026, 11, 15))).called(1);
    expect(vm.rangeDays, hasLength(31));
    expect((vm.canGoPrev, vm.canGoNext), (false, true));
    await vm.nextWeek();
    verify(() => repo.sessions('p1', from: DateTime(2026, 11, 16), to: DateTime(2026, 11, 30))).called(1);
    expect(vm.focusDay, DateTime(2026, 11, 20));
    expect((vm.canGoPrev, vm.canGoNext), (true, false));
    await vm.prevWeek();
    expect(vm.weekStart, oct(16));
  });

  test('satışı kapanan seans boş sayılmaz, gün kendiliğinden ona açılmaz', () async {
    stub(
      days: [SessionDay(date: oct(16)), SessionDay(date: oct(17))],
      slots: [
        slot('kapandi', oct(16, 12).add(const Duration(minutes: 20))).copyWith(saleClosed: true),
        slot('acik', oct(17, 9)),
      ],
    );
    final vm = build((first: oct(16), last: oct(22)));
    await vm.load();
    expect(vm.loadOn(oct(16)).free, 0);
    expect(vm.loadOn(oct(17)).free, 1);
    expect(vm.focusDay, oct(17));
  });

  test('gün kartı: boş saat sayısı, dolu, tatil, kapalı; saatleri geçen gün', () async {
    stub(
      days: [
        SessionDay(date: oct(16)),
        SessionDay(date: oct(17)),
        SessionDay(date: oct(18), status: DayStatus.holiday),
        SessionDay(date: oct(19)),
      ],
      slots: [
        slot('gecti', oct(16, 10)),
        slot('bos', oct(16, 18)),
        slot('dolu', oct(16, 19), booked: 60),
        slot('cmt-dolu', oct(17, 9), booked: 60),
        slot('tatil', oct(18, 9)),
      ],
    );
    final vm = build((first: oct(16), last: oct(22)));
    await vm.load();
    final today = vm.loadOn(oct(16));
    expect((today.kind, today.free), (DayLoadKind.open, 1));
    expect(vm.loadOn(oct(17)).kind, DayLoadKind.full);
    expect(vm.loadOn(oct(18)).kind, DayLoadKind.holiday);
    expect(vm.loadOn(oct(19)).kind, DayLoadKind.closed);
    // Sunucunun hiç döndürmediği gün de şeritte: seansı yok.
    expect(vm.loadOn(oct(21)).kind, DayLoadKind.closed);
    clock.value = oct(16, 20);
    expect(vm.loadOn(oct(16)).kind, DayLoadKind.past);
  });

  test('açılışta boş saati olan ilk gün; gün seçilince seçili saat düşer; en yakın boş gün', () async {
    final sali = slot('sal', oct(20, 9));
    stub(
      days: [for (var d = 16; d <= 22; d++) SessionDay(date: oct(d))],
      slots: [slot('cmt-dolu', oct(17, 9), booked: 60), sali, slot('prs', oct(22, 9))],
    );
    final vm = build((first: oct(16), last: oct(22)));
    await vm.load();
    expect(vm.focusDay, oct(20));
    vm.select(sali, vm.sessionDayOn(oct(20)));
    expect(vm.selectedSlot?.id, 'sal');

    vm.selectDay(oct(17));
    expect(vm.focusDay, oct(17));
    expect(vm.selectedSlot, isNull);
    expect(vm.nearestFreeDay, oct(20));

    // Sonrasında boş gün yoksa öncekilerin en yakını.
    vm.selectDay(oct(22));
    vm.selectDay(oct(21));
    expect(vm.nearestFreeDay, oct(22));
    vm.selectDay(oct(22));
    expect(vm.nearestFreeDay, oct(20));

    // Aralık dışı gün seçilmez.
    vm.selectDay(oct(30));
    expect(vm.focusDay, oct(22));
  });
}
