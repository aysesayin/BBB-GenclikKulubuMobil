import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view_model/buan_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  setUp(() {
    repo = MockBuanRepository(balance: 12450);
    when(() => repo.wallet()).thenAnswer((_) async => const Success(wallet));
    when(() => repo.level()).thenAnswer((_) async => const Success(level));
    when(() => repo.streak()).thenAnswer((_) async => Success(streak));
    when(() => repo.tasks()).thenAnswer(
      (_) async => Success([
        BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.steps)]),
        const BuanTaskGroup(id: 'empty', title: 'Boş'),
      ]),
    );
  });

  test('dört kaynağı birleştirir, boş bölümleri atar', () async {
    final vm = BuanViewModel(repo);
    await vm.load();
    final data = (vm.state as ViewSuccess<BuanHomeData>).data;
    expect(data.wallet?.balance, 12450);
    expect(data.level?.name, 'Kâşif');
    expect(data.streak?.days, 7);
    expect(data.groups.map((g) => g.id), ['daily']);
    expect(vm.allTasks.map((t) => t.type), [BuanTaskType.steps]);
    vm.dispose();
  });

  test('herhangi bir kaynak hata verirse hata durumu', () async {
    when(() => repo.streak()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = BuanViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewError<BuanHomeData>>());
    expect((vm.state as ViewError).isOffline, isTrue);
    vm.dispose();
  });

  test('canlı: cüzdan, seviye ve seri ucu yoksa yalnız görevlerle açılır, bakiye yok', () async {
    final live = MockBuanRepository();
    when(() => live.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.level()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.tasks()).thenAnswer(
      (_) async => Success([BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [task(BuanTaskType.declare)])]),
    );
    final vm = BuanViewModel(live);
    await vm.load();
    final data = (vm.state as ViewSuccess<BuanHomeData>).data;
    expect(data.wallet, isNull);
    expect(data.level, isNull);
    expect(data.streak, isNull);
    expect(vm.balance, isNull);
    expect(vm.allTasks.map((t) => t.type), [BuanTaskType.declare]);
    vm.dispose();
  });

  test('cüzdan ucu yokken görev listesi hata verirse hata durumu', () async {
    when(() => repo.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.tasks()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = BuanViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewError<BuanHomeData>>());
    vm.dispose();
  });

  test('paylaşılan bakiye değişince dinleyicileri uyarır', () async {
    final vm = BuanViewModel(repo);
    await vm.load();
    var notified = 0;
    vm.addListener(() => notified++);
    repo.balanceNotifier.value = 4450;
    expect(notified, 1);
    expect(vm.balance, 4450);
    vm.dispose();
  });

  group('routeFor', () {
    test('türüne göre ekran', () {
      expect(BuanViewModel.routeFor(task(BuanTaskType.watch)), Routes.watchEarn);
      expect(BuanViewModel.routeFor(task(BuanTaskType.steps)), Routes.steps);
      expect(BuanViewModel.routeFor(task(BuanTaskType.quiz)), Routes.quiz);
      expect(BuanViewModel.routeFor(task(BuanTaskType.invite)), Routes.invite);
      expect(BuanViewModel.routeFor(task(BuanTaskType.photo)), Routes.photoReport);
      expect(BuanViewModel.routeFor(task(BuanTaskType.spin)), Routes.dailySpin);
      expect(BuanViewModel.routeFor(task(BuanTaskType.qr)), Routes.qrScan);
    });

    test('akışı olmayan türler genel görev detayına gider', () {
      for (final t in [
        BuanTaskType.follow,
        BuanTaskType.volunteer,
        BuanTaskType.biko,
        BuanTaskType.idea,
        BuanTaskType.declare,
        BuanTaskType.survey,
        BuanTaskType.attend,
        BuanTaskType.appLogin,
        BuanTaskType.unknown,
      ]) {
        expect(BuanViewModel.routeFor(task(t, id: 'tsk-x')), Routes.task('tsk-x'), reason: t.name);
      }
    });

    test('kilitli ve tamamlanmış görev kendi akışına değil detaya gider', () {
      expect(BuanViewModel.routeFor(task(BuanTaskType.watch, status: BuanTaskStatus.locked, id: 'w')), Routes.task('w'));
      expect(BuanViewModel.routeFor(task(BuanTaskType.watch, status: BuanTaskStatus.done, id: 'w')), Routes.task('w'));
      expect(BuanViewModel.routeFor(task(BuanTaskType.invite, status: BuanTaskStatus.pending)), Routes.invite);
    });

    test('canlıda olayla tamamlanan görev (adım, davet, merkeze geliş) kendi akışına değil detaya gider', () {
      expect(BuanViewModel.routeFor(task(BuanTaskType.steps, id: 'oto').copyWith(automatic: true)), Routes.steps);
      for (final t in [BuanTaskType.invite, BuanTaskType.qr]) {
        final auto = task(t, id: 'oto').copyWith(automatic: true);
        expect(BuanViewModel.routeFor(auto), Routes.task('oto'), reason: t.name);
      }
    });
  });
}
