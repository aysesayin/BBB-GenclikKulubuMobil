import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_badge.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/badges/view_model/badges_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/history/view_model/history_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  setUpAll(() => registerFallbackValue(BuanTxFilter.all));
  setUp(() => repo = MockBuanRepository());

  group('BadgesViewModel', () {
    test('kazanılanlar önce; sayaç ve ilerleme', () async {
      when(() => repo.badges()).thenAnswer((_) async => const Success(badges));
      final vm = BadgesViewModel(repo);
      await vm.load();
      expect(vm.badges.map((b) => b.id), ['b2', 'b3', 'b1']);
      expect(vm.earnedCount, 2);
      expect(vm.total, 3);
      expect(vm.progress, closeTo(.667, .001));
    });

    test('boş liste → boş durum', () async {
      when(() => repo.badges()).thenAnswer((_) async => const Success(<BuanBadge>[]));
      final vm = BadgesViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewEmpty<List<BuanBadge>>>());
      expect(vm.soon, isFalse);
    });

    test('canlıda rozet ucu yok → "Yakında" (sayı yok); başka hata "Yakında" sayılmaz', () async {
      when(() => repo.badges()).thenAnswer((_) async => const Failure(UnavailableException()));
      final vm = BadgesViewModel(repo);
      await vm.load();
      expect(vm.soon, isTrue);
      expect(vm.total, 0);
      when(() => repo.badges()).thenAnswer((_) async => const Failure(NetworkException()));
      await vm.load();
      expect(vm.soon, isFalse);
    });
  });

  group('HistoryViewModel', () {
    final d16 = DateTime(2026, 10, 16, 9), d15 = DateTime(2026, 10, 15, 19);
    final page1 = BuanTransactionPage(
      items: [tx('a', 750, d16), tx('b', -8000, d15), tx('c', 300, d15)],
      nextCursor: 'c2',
      summary: BuanMonthSummary(month: DateTime(2026, 10), earned: 6850, spent: 8000),
    );
    final page2 = BuanTransactionPage(items: [tx('c', 300, d15), tx('d', 100, DateTime(2026, 10, 14))]);

    void stub() {
      when(
        () => repo.transactions(
          filter: any(named: 'filter'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer((inv) async {
        final cursor = inv.namedArguments[#cursor] as String?;
        return Success(cursor == null ? page1 : page2);
      });
    }

    test('BU\'AN geçmişi: görev ve bonus satırları (tanınmayan bonus türü dahil) atlanmadan, sırasıyla', () async {
      final rows = [
        BuanTransaction(id: 'b1', title: 'Giriş serisi', amount: 500, createdAt: d16, source: BuanTxSource.bonus, bonusKind: BuanBonusKind.streak),
        BuanTransaction(id: 'g1', title: 'Takip Et', amount: 300, createdAt: d16, status: BuanTxStatus.rejected, note: 'Takip görünmüyor.'),
        BuanTransaction(id: 'b2', title: 'Yeni bonus', amount: 40, createdAt: d15, source: BuanTxSource.bonus),
      ];
      when(() => repo.transactions(filter: any(named: 'filter'), cursor: any(named: 'cursor')))
          .thenAnswer((_) async => Success(BuanTransactionPage(items: rows)));
      final vm = HistoryViewModel(repo);
      await vm.load();
      final items = (vm.state as ViewSuccess<List<BuanTransaction>>).data;
      expect(items.map((t) => (t.id, t.source, t.bonusKind)), [
        ('b1', BuanTxSource.bonus, BuanBonusKind.streak),
        ('g1', BuanTxSource.buan, null),
        ('b2', BuanTxSource.bonus, null),
      ]);
      expect(HistoryViewModel.groupByDay(items).map((d) => d.items.length), [2, 1]);
      expect(vm.hasMore, isFalse);
    });

    test('ilk sayfa + ay özeti', () async {
      stub();
      final vm = HistoryViewModel(repo);
      await vm.load();
      expect((vm.state as ViewSuccess<List<BuanTransaction>>).data, hasLength(3));
      expect(vm.summary?.earned, 6850);
      expect(vm.hasMore, isTrue);
    });

    test('imleçle sonraki sayfa eklenir, tekrar eden kayıt atlanır', () async {
      stub();
      final vm = HistoryViewModel(repo);
      await vm.load();
      await vm.loadMore();
      verify(() => repo.transactions(filter: BuanTxFilter.all, cursor: 'c2')).called(1);
      final ids = (vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id);
      expect(ids, ['a', 'b', 'c', 'd']);
      expect(vm.hasMore, isFalse);
      await vm.loadMore();
      verifyNever(() => repo.transactions(filter: BuanTxFilter.all, cursor: 'c2'));
    });

    test('filtre sunucuya gider ve istemcide de uygulanır', () async {
      stub();
      final vm = HistoryViewModel(repo);
      await vm.load();
      await vm.setFilter(BuanTxFilter.spend);
      verify(() => repo.transactions(filter: BuanTxFilter.spend)).called(1);
      expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['b']);
      await vm.setFilter(BuanTxFilter.earn);
      expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['a', 'c']);
    });

    test('sayfa alınamazsa kaydırma hemen yeniden istemez; yenileme sıfırlar', () async {
      when(
        () => repo.transactions(
          filter: any(named: 'filter'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer((inv) async => inv.namedArguments[#cursor] == null ? Success(page1) : const Failure(NetworkException()));
      final vm = HistoryViewModel(repo);
      await vm.load();
      await vm.loadMore();
      await vm.loadMore();
      await vm.loadMore();
      verify(() => repo.transactions(filter: BuanTxFilter.all, cursor: 'c2')).called(1);
      expect(vm.loadingMore, isFalse);

      stub();
      await vm.refresh();
      await vm.loadMore();
      expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['a', 'b', 'c', 'd']);
    });

    test('sayfa yüklenirken yenileme: eski istek bayrağı kilitlemez, sonraki loadMore çalışır', () async {
      final slow = Completer<ApiResult<BuanTransactionPage>>();
      var stalled = false;
      when(
        () => repo.transactions(
          filter: any(named: 'filter'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer((inv) async {
        final cursor = inv.namedArguments[#cursor] as String?;
        if (cursor == null) return Success(page1);
        // İlk sonraki sayfa isteği yenilemeden sonra yanıtlanır.
        if (!stalled) {
          stalled = true;
          return slow.future;
        }
        return Success(page2);
      });
      final vm = HistoryViewModel(repo);
      await vm.load();
      final stale = vm.loadMore();
      expect(vm.loadingMore, isTrue);

      await vm.refresh();
      expect(vm.loadingMore, isFalse);

      await vm.loadMore();
      expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['a', 'b', 'c', 'd']);

      // Geç gelen eski sayfa yeni durumu bozmaz.
      slow.complete(Success(BuanTransactionPage(items: [tx('x', 1, d15)])));
      await stale;
      expect((vm.state as ViewSuccess<List<BuanTransaction>>).data.map((t) => t.id), ['a', 'b', 'c', 'd']);
      expect(vm.loadingMore, isFalse);
    });

    test('hata → hata durumu', () async {
      when(
        () => repo.transactions(
          filter: any(named: 'filter'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = HistoryViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewError<List<BuanTransaction>>>());
    });

    test('günlere göre gruplama', () {
      final groups = HistoryViewModel.groupByDay(page1.items);
      expect(groups.map((g) => g.day), [DateTime(2026, 10, 16), DateTime(2026, 10, 15)]);
      expect(groups[1].items.map((t) => t.id), ['b', 'c']);
    });
  });
}
