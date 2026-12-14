import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/catalog/catalog.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/catalog_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/place_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/catalog/view_model/calendar_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/catalog/view_model/place_services_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/catalog/view_model/program_lessons_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/catalog/view_model/trainer_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _CatalogRepo extends Mock implements CatalogRepository {}

class _PlaceRepo extends Mock implements PlaceRepository {}

ProgramLesson _lesson(String id, DateTime start) =>
    ProgramLesson(id: id, startsAt: start, endsAt: start.add(const Duration(hours: 1)));

CalendarSession _session(String id) =>
    CalendarSession(id: id, programId: 'p-$id', programName: id, startsAt: DateTime(2026, 12, 11, 10), endsAt: DateTime(2026, 12, 11, 11));

void main() {
  setUpAll(() => registerFallbackValue(DateTime(2026)));

  group('ProgramLessonsViewModel', () {
    late _CatalogRepo repo;
    final now = DateTime(2026, 12, 11, 15);

    setUp(() => repo = _CatalogRepo());

    test('geçmiş dersler atılır (bugünkü kalır); 4 satır, aç/kapa', () async {
      when(() => repo.lessons('p1')).thenAnswer(
        (_) async => Success([
          _lesson('gecmis', DateTime(2026, 12, 10, 9)),
          for (var i = 0; i < 6; i++) _lesson('d$i', DateTime(2026, 12, 11 + i, 9)),
        ]),
      );
      final vm = ProgramLessonsViewModel(repo, 'p1', now: () => now);
      await vm.load();
      expect(vm.all.map((l) => l.id), ['d0', 'd1', 'd2', 'd3', 'd4', 'd5']);
      expect(vm.visible, hasLength(ProgramLessonsViewModel.collapsedCount));
      expect((vm.canToggle, vm.hiddenCount), (true, 2));
      vm.toggle();
      expect((vm.visible.length, vm.expanded, vm.hiddenCount), (6, true, 0));
    });

    test('yaklaşan ders yoksa boş; hata → bölüm çizilmez (liste boş)', () async {
      when(() => repo.lessons('p1')).thenAnswer((_) async => Success([_lesson('gecmis', DateTime(2026, 12, 1, 9))]));
      final vm = ProgramLessonsViewModel(repo, 'p1', now: () => now);
      await vm.load();
      expect(vm.state, isA<ViewEmpty<List<ProgramLesson>>>());

      when(() => repo.lessons('p2')).thenAnswer((_) async => const Failure(NotFoundException()));
      final failing = ProgramLessonsViewModel(repo, 'p2', now: () => now);
      await failing.load();
      expect(failing.visible, isEmpty);
      expect(failing.canToggle, isFalse);
    });
  });

  test('TrainerViewModel: eğitmen yüklenir', () async {
    final repo = _CatalogRepo();
    when(() => repo.trainer('e1')).thenAnswer((_) async => const Success(TrainerProfile(id: 'e1', title: 'Antrenör', rating: 4.5)));
    final vm = TrainerViewModel(repo, 'e1');
    await vm.load();
    expect(vm.state.dataOrNull?.title, 'Antrenör');
  });

  group('CalendarViewModel', () {
    late _CatalogRepo repo;
    final now = DateTime(2026, 12, 11, 8);

    setUp(() => repo = _CatalogRepo());

    test('bugünle istenir; 21 günlük şerit; seans olan gün işaretli', () async {
      when(() => repo.calendar(date: any(named: 'date'))).thenAnswer(
        (_) async => Success([
          CalendarDay(date: DateTime(2026, 12, 11), sessions: [_session('a')]),
          CalendarDay(date: DateTime(2026, 12, 12)),
        ]),
      );
      final vm = CalendarViewModel(repo, now: () => now);
      await vm.load();
      verify(() => repo.calendar(date: DateTime(2026, 12, 11))).called(1);
      expect(vm.days, hasLength(CalendarViewModel.stripDays));
      expect(vm.sessions.map((s) => s.id), ['a']);
      expect((vm.hasSessions(DateTime(2026, 12, 11)), vm.hasSessions(DateTime(2026, 12, 12))), (true, false));
    });

    test('pencere içindeki gün yeniden istemez; pencere dışı gün o günle yeniden ister', () async {
      when(() => repo.calendar(date: any(named: 'date'))).thenAnswer(
        (inv) async => Success([CalendarDay(date: inv.namedArguments[#date] as DateTime, sessions: [_session('x')])]),
      );
      final vm = CalendarViewModel(repo, now: () => now);
      await vm.load();
      clearInteractions(repo);
      await vm.selectDay(DateTime(2026, 12, 11, 18));
      verifyNever(() => repo.calendar(date: any(named: 'date')));

      await vm.selectDay(DateTime(2026, 12, 20));
      verify(() => repo.calendar(date: DateTime(2026, 12, 20))).called(1);
      expect(vm.isSelected(DateTime(2026, 12, 20)), isTrue);
      expect(vm.selectedDay?.date, DateTime(2026, 12, 20));
    });
  });

  test('PlaceServicesViewModel: boş liste → ViewEmpty (bölüm yedeğe düşer)', () async {
    final repo = _PlaceRepo();
    when(() => repo.services('yer')).thenAnswer((_) async => const Success(<PlaceOffering>[]));
    final vm = PlaceServicesViewModel(repo, 'yer');
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<PlaceOffering>>>());
    expect(vm.items, isEmpty);

    when(() => repo.services('dolu')).thenAnswer((_) async => const Success([PlaceOffering(id: 'h', name: 'Havuz')]));
    final full = PlaceServicesViewModel(repo, 'dolu');
    await full.load();
    expect(full.items.single.name, 'Havuz');
  });
}
