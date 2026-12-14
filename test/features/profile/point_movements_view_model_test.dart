import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/point_movement.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/point_movements/view_model/point_movements_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../buan/buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  PointMovement m(String id, int amount, DateTime at, {PointMovementType type = PointMovementType.earn}) =>
      PointMovement(id: id, type: type, amount: amount, at: at);

  setUp(() {
    repo = MockBuanRepository(balance: 420);
    when(repo.giftMarketEnabled).thenAnswer((_) async => true);
  });

  test('ilk sayfa, sonraki sayfa (tekrarsız) ve harcanabilir bakiye', () async {
    when(() => repo.pointMovements()).thenAnswer(
      (_) async => Success(PointMovementPage(items: [m('a', 50, DateTime(2026, 12, 11, 10)), m('b', -30, DateTime(2026, 12, 10))], nextPage: 2)),
    );
    when(() => repo.pointMovements(page: 2)).thenAnswer(
      (_) async => Success(PointMovementPage(items: [m('b', -30, DateTime(2026, 12, 10)), m('c', 5, DateTime(2026, 12, 9))])),
    );
    final vm = PointMovementsViewModel(repo);
    await vm.load();
    expect(vm.balance, 420);
    expect(vm.hasMore, isTrue);
    await vm.loadMore();
    expect(vm.state.dataOrNull?.map((x) => x.id), ['a', 'b', 'c']);
    expect(vm.hasMore, isFalse);
    verify(repo.loadGiftBalance).called(1);
    vm.dispose();
  });

  test('boş liste → boş durum', () async {
    when(() => repo.pointMovements()).thenAnswer((_) async => const Success(PointMovementPage()));
    final vm = PointMovementsViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<PointMovement>>>());
  });

  test('503 (pazar/merkez kapalı) → yakında; 422 merkez hesabı yok → bağlı değil', () async {
    when(() => repo.pointMovements()).thenAnswer((_) async => const Failure(MaintenanceException(code: 'hediye.kapali')));
    final vm = PointMovementsViewModel(repo);
    await vm.load();
    expect((vm.soon, vm.notLinked), (true, false));

    when(() => repo.pointMovements()).thenAnswer((_) async => const Failure(ValidationException(code: 'hediye.merkez_hesabi_yok')));
    await vm.load();
    expect((vm.soon, vm.notLinked), (false, true));

    when(() => repo.pointMovements()).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    expect((vm.soon, vm.notLinked), (false, false));
  });

  test('gün başlıkları: ardışık aynı gün tek grupta', () {
    final groups = PointMovementsViewModel.groupByDay([
      m('a', 1, DateTime(2026, 12, 11, 18)),
      m('b', 1, DateTime(2026, 12, 11, 9)),
      m('c', 1, DateTime(2026, 12, 9, 9)),
    ]);
    expect(groups.map((g) => (g.day, g.items.length)), [(DateTime(2026, 12, 11), 2), (DateTime(2026, 12, 9), 1)]);
  });
}
