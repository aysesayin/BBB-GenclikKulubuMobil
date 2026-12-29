import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/point_movement.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view_model/gift_goal_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'buan_fixtures.dart';

void main() {
  final now = DateTime(2026, 12, 18, 12);
  PointMovement earn(int amount, int daysAgo, {PointMovementType type = PointMovementType.earn}) =>
      PointMovement(id: '$amount-$daysAgo', type: type, amount: amount, at: now.subtract(Duration(days: daysAgo)));

  group('hedef seçimi', () {
    test('seçilen hediye öncelikli; yoksa en ucuz alınamayan, o da yoksa en ucuz; tükenen hedef olmaz', () {
      final items = [
        reward(id: 'pahali', price: 40000),
        reward(id: 'ucuz', price: 8000),
        reward(id: 'orta', price: 25000),
        reward(id: 'biten', price: 9000, stock: 0),
      ];
      expect(GiftGoalStore.pick(items, balance: 12450)?.id, 'orta');
      expect(GiftGoalStore.pick(items, balance: 12450, chosenId: 'pahali')?.id, 'pahali');
      expect(GiftGoalStore.pick(items, balance: 12450, chosenId: 'biten')?.id, 'orta');
      expect(GiftGoalStore.pick(items, balance: 99999)?.id, 'ucuz');
      expect(GiftGoalStore.choices(items).map((r) => r.id), ['ucuz', 'orta', 'pahali']);
      expect(GiftGoalStore.pick([reward(stock: 0)], balance: 0), isNull);
    });

    test('kişiye göre cihazda saklanır', () async {
      SharedPreferences.setMockInitialValues({});
      final cache = CacheStore(await SharedPreferences.getInstance());
      final repo = MockBuanRepository();
      var user = 'u1';
      final store = GiftGoalStore(repo, cache: cache, userId: () => user);
      var notified = 0;
      store.addListener(() => notified++);
      await store.setGoal('h1');
      expect(store.goalId, 'h1');
      expect(notified, 1);
      // Yeni açılış: bellek boş, cihazdan okunur.
      expect(GiftGoalStore(repo, cache: cache, userId: () => 'u1').goalId, 'h1');
      user = 'u2';
      expect(store.goalId, isNull);
    });
  });

  group('kazanç hızı', () {
    test('son 7 günün kazanımları / 7; harcama, iade ve eski hareket sayılmaz', () {
      final page = PointMovementPage(
        items: [
          earn(1500, 0),
          earn(-20000, 1, type: PointMovementType.spend),
          earn(500, 2, type: PointMovementType.refund),
          earn(5500, 6),
          earn(9000, 9),
        ],
      );
      expect(GiftGoalStore.paceOf(page, now: now), (daily: 1000, week: 7000));
    });

    test('sayfa 7 günü kapsamıyorsa kapsanan günlere bölünür, haftalık toplam yok', () {
      final page = PointMovementPage(items: [earn(600, 0), earn(600, 2)], nextPage: 2);
      // Haftanın kalanı sonraki sayfada: haftalık toplam bilinmez.
      expect(GiftGoalStore.paceOf(page, now: now), (daily: 600, week: null));
      // Sonraki sayfa yoksa hareketlerin hepsi elde: toplam haftalık.
      expect(GiftGoalStore.paceOf(PointMovementPage(items: [earn(600, 0), earn(600, 2)]), now: now), (daily: 171, week: 1200));
    });

    test('kazanç yoksa hız yok', () {
      expect(GiftGoalStore.paceOf(const PointMovementPage(), now: now), isNull);
      expect(GiftGoalStore.paceOf(PointMovementPage(items: [earn(-500, 1, type: PointMovementType.spend)]), now: now), isNull);
    });

    test('hız 10 dakika bellekte; hata önbelleğe yazılmaz', () async {
      final repo = MockBuanRepository();
      var at = now;
      final store = GiftGoalStore(repo, now: () => at);
      when(() => repo.pointMovements(page: any(named: 'page'))).thenAnswer((_) async => Success(PointMovementPage(items: [earn(7000, 1)])));
      expect(await store.dailyPace(), 1000);
      expect(await store.dailyPace(), 1000);
      verify(() => repo.pointMovements(page: any(named: 'page'))).called(1);
      at = now.add(const Duration(minutes: 11));
      when(() => repo.pointMovements(page: any(named: 'page'))).thenAnswer((_) async => const Failure(NetworkException()));
      expect(await store.dailyPace(), isNull);
    });

    test('tahmini gün: yukarı yuvarlanır; bir yıldan uzunsa yazılmaz', () {
      expect(GiftGoalStore.daysTo(16550, 1100), 16);
      expect(GiftGoalStore.daysTo(1196550, 1100), isNull);
      expect(GiftGoalStore.daysTo(100, null), isNull);
      expect(GiftGoalStore.daysTo(0, 1100), isNull);
    });
  });

  test('yüzde: alınamıyorsa en çok 99', () {
    expect(GiftGoalStore.percent(3450, 20000), 17);
    expect(GiftGoalStore.percent(19990, 20000), 99);
    expect(GiftGoalStore.percent(20000, 20000), 100);
    expect(GiftGoalStore.percent(5, 0), 100);
  });
}
