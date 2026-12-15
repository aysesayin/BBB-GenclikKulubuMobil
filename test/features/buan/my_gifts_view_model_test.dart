import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view_model/my_gifts_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

MyGift _gift(String id) => MyGift(id: id, title: id, points: 100, createdAt: DateTime(2026, 12, 1), status: GiftStatus.received);

void main() {
  test('Hediyelerim: ilk sayfa, sonraki sayfa eklenir, tekrar eden atılır; boşsa boş durum', () async {
    final repo = MockBuanRepository();
    when(() => repo.myGifts()).thenAnswer((_) async => Success(MyGiftsPage(items: [_gift('a'), _gift('b')], nextPage: 2)));
    when(() => repo.myGifts(page: 2)).thenAnswer((_) async => Success(MyGiftsPage(items: [_gift('b'), _gift('c')])));
    final vm = MyGiftsViewModel(repo);
    await vm.load();
    expect(vm.hasMore, isTrue);
    await vm.loadMore();
    expect((vm.state as ViewSuccess<List<MyGift>>).data.map((g) => g.id), ['a', 'b', 'c']);
    expect(vm.hasMore, isFalse);

    when(() => repo.myGifts()).thenAnswer((_) async => const Success(MyGiftsPage()));
    await vm.refresh();
    expect(vm.state, isA<ViewEmpty<List<MyGift>>>());
  });

  test('sayfa alınamazsa kaydırma hemen yeniden istemez; yenileme sıfırlar', () async {
    final repo = MockBuanRepository();
    when(() => repo.myGifts()).thenAnswer((_) async => Success(MyGiftsPage(items: [_gift('a')], nextPage: 2)));
    when(() => repo.myGifts(page: 2)).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = MyGiftsViewModel(repo);
    await vm.load();
    await vm.loadMore();
    await vm.loadMore();
    verify(() => repo.myGifts(page: 2)).called(1);

    when(() => repo.myGifts(page: 2)).thenAnswer((_) async => Success(MyGiftsPage(items: [_gift('b')])));
    await vm.refresh();
    await vm.loadMore();
    expect((vm.state as ViewSuccess<List<MyGift>>).data.map((g) => g.id), ['a', 'b']);
  });

  test('sayfa yüklenirken yenileme: eski istek bayrağı kilitlemez, sonraki loadMore çalışır', () async {
    final repo = MockBuanRepository();
    when(() => repo.myGifts()).thenAnswer((_) async => Success(MyGiftsPage(items: [_gift('a')], nextPage: 2)));
    final slow = Completer<ApiResult<MyGiftsPage>>();
    when(() => repo.myGifts(page: 2)).thenAnswer((_) => slow.future);
    final vm = MyGiftsViewModel(repo);
    await vm.load();
    final stale = vm.loadMore();
    expect(vm.loadingMore, isTrue);

    await vm.refresh();
    expect(vm.loadingMore, isFalse);

    when(() => repo.myGifts(page: 2)).thenAnswer((_) async => Success(MyGiftsPage(items: [_gift('b')])));
    await vm.loadMore();
    expect((vm.state as ViewSuccess<List<MyGift>>).data.map((g) => g.id), ['a', 'b']);

    // Geç gelen eski sayfa yeni durumu bozmaz.
    slow.complete(Success(MyGiftsPage(items: [_gift('x')])));
    await stale;
    expect((vm.state as ViewSuccess<List<MyGift>>).data.map((g) => g.id), ['a', 'b']);
    expect(vm.loadingMore, isFalse);
  });
}
