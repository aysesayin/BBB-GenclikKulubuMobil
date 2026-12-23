import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/points/view_model/points_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../buan/buan_fixtures.dart';

BuanTransaction _row(String id) => BuanTransaction(id: id, title: id, amount: 10, createdAt: DateTime(2026, 12, 2));

void main() {
  late MockBuanRepository repo;

  setUp(() {
    repo = MockBuanRepository();
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
  });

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

  group('bakiye: BU\'AN özeti (buan/ozetim) tek kaynak', () {
    setUp(() => when(() => repo.points()).thenAnswer((_) async => Success(PointsPage(items: [_row('a')], earned: 300))));

    test('özet okunursa kart onu çizer; hediye-bakiyem istenmez', () async {
      when(() => repo.summary()).thenAnswer((_) async => const Success(BuanSummary(totalEarned: 300, wallet: BuanWalletState.closed)));
      final vm = PointsViewModel(repo);
      await vm.load();
      await pumpEventQueue();
      expect((vm.summary?.wallet, vm.summaryFailed), (BuanWalletState.closed, false));
      verifyNever(() => repo.giftMarketEnabled());
      verifyNever(() => repo.loadGiftBalance());
    });

    test('uç yoksa (eski sunucu) eski yol: pazar açıksa hediye-bakiyem', () async {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
      final vm = PointsViewModel(repo);
      await vm.load();
      await pumpEventQueue();
      expect((vm.summary, vm.summaryFailed), (null, false));
      verify(() => repo.loadGiftBalance()).called(1);
    });

    test('okunamazsa "alınamadı"; "Yeniden dene" özeti yeniden okur', () async {
      when(() => repo.summary()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = PointsViewModel(repo);
      await vm.load();
      await pumpEventQueue();
      expect(vm.summaryFailed, isTrue);
      when(() => repo.summary()).thenAnswer((_) async => const Success(BuanSummary(spendable: 10, totalEarned: 300)));
      await vm.retrySummary();
      expect((vm.summary?.spendable, vm.summaryFailed), (10, false));
    });
  });

  test('sayfa alınamazsa kaydırma hemen yeniden istemez; yenileme sıfırlar', () async {
    when(() => repo.points()).thenAnswer((_) async => Success(PointsPage(items: [_row('a')], nextPage: 2)));
    when(() => repo.points(page: 2)).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = PointsViewModel(repo);
    await vm.load();
    await vm.loadMore();
    await vm.loadMore();
    await vm.loadMore();
    verify(() => repo.points(page: 2)).called(1);

    await vm.refresh();
    await vm.loadMore();
    verify(() => repo.points(page: 2)).called(1);
  });

  test('sayfa yüklenirken yenileme: eski istek bayrağı kilitlemez, sonraki loadMore çalışır', () async {
    when(() => repo.points()).thenAnswer((_) async => Success(PointsPage(items: [_row('a')], nextPage: 2)));
    final slow = Completer<ApiResult<PointsPage>>();
    when(() => repo.points(page: 2)).thenAnswer((_) => slow.future);
    final vm = PointsViewModel(repo);
    await vm.load();
    final stale = vm.loadMore();
    expect(vm.loadingMore, isTrue);

    await vm.refresh();
    expect(vm.loadingMore, isFalse);

    when(() => repo.points(page: 2)).thenAnswer((_) async => Success(PointsPage(items: [_row('b')])));
    await vm.loadMore();
    expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['a', 'b']);

    // Geç gelen eski sayfa yeni durumu bozmaz.
    slow.complete(Success(PointsPage(items: [_row('x')])));
    await stale;
    expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['a', 'b']);
    expect(vm.loadingMore, isFalse);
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

  test('hediye pazarı kapalıysa cüzdan bakiyesi okunmaz: bakiye boş, özet Bursa Hesabı notunu yazar', () async {
    when(() => repo.points()).thenAnswer((_) async => Success(PointsPage(items: [_row('a')], earned: 10)));
    final vm = PointsViewModel(repo);
    await vm.load();
    await pumpEventQueue();
    verify(() => repo.giftMarketEnabled()).called(1);
    verifyNever(() => repo.loadGiftBalance());
    expect(vm.balance, isNull);
  });

  test('pazar açıksa bakiye (hediye-bakiyem) listeyi bekletmeden yüklenir; gelince ekran yenilenir, dispose sonrası dinlenmez', () async {
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
    when(() => repo.loadGiftBalance()).thenAnswer((_) async {
      repo.balanceNotifier.value = 4200;
      return const Success(4200);
    });
    when(() => repo.points()).thenAnswer((_) async => Success(PointsPage(items: [_row('a')], earned: 10)));
    final vm = PointsViewModel(repo);
    var notified = 0;
    vm.addListener(() => notified++);

    await vm.load();
    await pumpEventQueue();
    verify(() => repo.loadGiftBalance()).called(1);
    expect(vm.balance, 4200);
    expect(vm.state, isA<ViewSuccess<List<BuanTransaction>>>());

    final before = notified;
    repo.balanceNotifier.value = 4100;
    expect(notified, before + 1);
    expect(vm.balance, 4100);

    vm.dispose();
    repo.balanceNotifier.value = 4000;
    expect(notified, before + 1);
  });
}
