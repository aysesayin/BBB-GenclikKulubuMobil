import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/points/view_model/points_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../buan/buan_fixtures.dart';

BuanTransaction _row(String id) => BuanTransaction(id: id, title: id, amount: 10, createdAt: DateTime(2026, 12, 2));

void main() {
  late MockBuanRepository repo;

  setUp(() => repo = MockBuanRepository());

  test('ilk sayfa: satırlar ve toplamlar; sonraki sayfa eklenir, tekrar eden satır atılır', () async {
    when(() => repo.points()).thenAnswer(
      (_) async => Success(PointsPage(items: [_row('a'), _row('b')], earned: 300, pending: 40, nextPage: 2)),
    );
    when(() => repo.points(page: 2)).thenAnswer((_) async => Success(PointsPage(items: [_row('b'), _row('c')])));
    final vm = PointsViewModel(repo);
    await vm.load();
    expect(vm.totals, (earned: 300, pending: 40));
    expect(vm.hasMore, isTrue);

    await vm.loadMore();
    expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['a', 'b', 'c']);
    expect(vm.hasMore, isFalse);
    await vm.loadMore();
    verify(() => repo.points(page: 2)).called(1);
  });

  test('puan yoksa boş durum; hata önceki listeyi korur', () async {
    when(() => repo.points()).thenAnswer((_) async => const Success(PointsPage()));
    final vm = PointsViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<BuanTransaction>>>());

    when(() => repo.points()).thenAnswer((_) async => Success(PointsPage(items: [_row('a')])));
    await vm.refresh();
    when(() => repo.points()).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.refresh();
    final error = vm.state as ViewError<List<BuanTransaction>>;
    expect(error.cached?.single.id, 'a');
  });
}
