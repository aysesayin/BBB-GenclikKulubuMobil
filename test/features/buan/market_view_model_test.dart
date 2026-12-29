import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/point_movement.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view_model/gift_goal_store.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view_model/market_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  setUp(() {
    repo = MockBuanRepository(balance: 12450);
    when(() => repo.market()).thenAnswer((_) async => Success(market));
    when(() => repo.wallet()).thenAnswer((_) async => const Success(wallet));
  });

  test('yükler; hedef en ucuz alınamayan hediye; en yakın sırası', () async {
    final vm = MarketViewModel(repo);
    await vm.load();
    expect(vm.visibleItems, hasLength(3));
    expect(vm.categories, hasLength(2));
    // Bakiye 12.450: teleferik (8.000) alınabilir, hedef en ucuz alınamayan yemek (25.000).
    expect(vm.goal?.id, 'rwd-yemek');
    expect(vm.goalChosen, isFalse);
    expect(vm.percentOf(market.items[2]), 49);
    expect(vm.percentOf(market.items[0]), 100);
    expect(vm.sort, MarketSort.nearest);
    expect(vm.sorted.map((r) => r.id), ['rwd-teleferik', 'rwd-yemek', 'rwd-kapadokya']);
    // Üç hediye kısaltılmaz, büyük ödül şeridi yok.
    expect(vm.collapsed, isFalse);
    expect(vm.bigPrizes, isEmpty);
    verifyNever(() => repo.wallet());
  });

  test('bakiyeyi hediye bakiyesinden okur (canlıda cüzdan yok); yenilemede yeniden okur', () async {
    repo = MockBuanRepository();
    when(() => repo.market()).thenAnswer((_) async => Success(market));
    var earned = 0;
    when(() => repo.loadGiftBalance()).thenAnswer((_) async {
      repo.balanceNotifier.value = 12450 + earned;
      return Success(repo.balanceNotifier.value!);
    });
    final vm = MarketViewModel(repo);
    await vm.load();
    expect(vm.balance, 12450);
    earned = 500; // bu arada görevden puan geldi
    await vm.refresh();
    expect(vm.balance, 12950);
    verify(() => repo.loadGiftBalance()).called(2);
    verifyNever(() => repo.wallet());
  });

  test('kategori filtresi', () async {
    final vm = MarketViewModel(repo);
    await vm.load();
    vm.selectCategory('travel');
    expect(vm.visibleItems.map((r) => r.id), ['rwd-kapadokya']);
    expect(vm.sorted.map((r) => r.id), ['rwd-kapadokya']);
    vm.selectCategory(null);
    expect(vm.visibleItems, hasLength(3));
  });

  test('sıralama: en yakın, ucuzdan, son kalanlar; tükenen sonda; süzgeçle boşalan "Son kalanlar" en yakına döner', () async {
    final live = BuanMarket(
      items: [
        reward(id: 'pahali', price: 90000, stock: 3, cat: 'a'),
        reward(id: 'ucuz', price: 5000, stock: 100, cat: 'b'),
        reward(id: 'tukendi', price: 1000, stock: 0, cat: 'b'),
        reward(id: 'yetiyor', price: 10000, stock: 100, cat: 'b'),
        reward(id: 'yakin', price: 14000, stock: 1, cat: 'a'),
        reward(id: 'sinirsiz', price: 50000, cat: 'b').copyWith(stock: null),
      ],
    );
    when(() => repo.market()).thenAnswer((_) async => Success(live));
    final vm = MarketViewModel(repo);
    await vm.load();
    List<String> ids() => [for (final r in vm.sorted) r.id];
    // Bakiye 12.450: önce yetenler (pahalıdan ucuza), sonra yetmeyenler (ucuzdan pahalıya), sonda tükenen.
    expect(ids(), ['yetiyor', 'ucuz', 'yakin', 'sinirsiz', 'pahali', 'tukendi']);
    vm.selectSort(MarketSort.cheapest);
    expect(ids(), ['ucuz', 'yetiyor', 'yakin', 'sinirsiz', 'pahali', 'tukendi']);
    expect(vm.hasLastOnes, isTrue);
    vm.selectSort(MarketSort.lastOnes);
    expect(ids(), ['yakin', 'pahali']);
    vm.selectCategory('b');
    expect(vm.hasLastOnes, isFalse);
    expect(vm.sort, MarketSort.nearest);
    expect(ids(), ['yetiyor', 'ucuz', 'sinirsiz', 'tukendi']);
    vm.clearFilters();
    expect(vm.sort, MarketSort.nearest);
    expect(ids(), hasLength(6));
    vm.dispose();
  });

  test('en yakında ilk 6 hediye, "Bütün hediyeler" hepsini açar; büyük ödüller ilk 6 dışındaki pahalılar', () async {
    final prices = [20000, 40000, 50000, 80000, 80000, 120000, 160000, 280000, 350000, 1200000];
    when(() => repo.market()).thenAnswer(
      (_) async => Success(BuanMarket(items: [for (var i = 0; i < prices.length; i++) reward(id: 'h$i', price: prices[i], stock: 100)])),
    );
    repo.balanceNotifier.value = 3450;
    final vm = MarketViewModel(repo);
    await vm.load();
    expect(vm.collapsed, isTrue);
    expect(vm.sorted.take(MarketViewModel.nearCount).map((r) => r.price), [20000, 40000, 50000, 80000, 80000, 120000]);
    // En ucuzun (20.000) 15 katından pahalı olanlar.
    expect(vm.bigPrizes.map((r) => r.price), [350000, 1200000]);
    // Büyük ödül ilk 6'ya girince şeritte yinelenmez.
    repo.balanceNotifier.value = 400000;
    expect(vm.sorted.first.price, 350000);
    expect(vm.bigPrizes.map((r) => r.price), [1200000]);
    vm.showAll();
    expect(vm.collapsed, isFalse);
    // Sıra değişince yeniden kısa liste.
    vm.selectSort(MarketSort.cheapest);
    expect(vm.collapsed, isFalse);
    vm.selectSort(MarketSort.nearest);
    expect(vm.collapsed, isTrue);
    vm.dispose();
  });

  test('teslim türüne göre süzgeç yok: elden ve kargo hediyeleri birlikte listede', () async {
    final live = BuanMarket(
      items: [
        reward(id: 'h1', price: 20000).copyWith(delivery: GiftDelivery.inPerson),
        reward(id: 'h2', price: 120000).copyWith(delivery: GiftDelivery.cargo),
        reward(id: 'h3', price: 1200000).copyWith(delivery: GiftDelivery.inPerson),
      ],
    );
    when(() => repo.market()).thenAnswer((_) async => Success(live));
    final vm = MarketViewModel(repo);
    await vm.load();
    expect(vm.visibleItems, hasLength(3));
    expect(vm.sorted.map((r) => r.id), ['h1', 'h2', 'h3']);
  });

  test('hedef seçilir ve bakiye değişince yüzde güncellenir; tükenen hediye hedef olmaz', () async {
    final goals = GiftGoalStore(repo);
    final vm = MarketViewModel(repo, goals: goals);
    await vm.load();
    await vm.setGoal('rwd-kapadokya');
    expect(vm.goal?.id, 'rwd-kapadokya');
    expect(vm.goalChosen, isTrue);
    repo.balanceNotifier.value = 20000;
    expect(vm.percentOf(vm.goal!), 50);
    when(() => repo.market()).thenAnswer(
      (_) async => Success(market.copyWith(items: [for (final r in market.items) r.id == 'rwd-kapadokya' ? r.copyWith(stock: 0) : r])),
    );
    await vm.refresh();
    expect(vm.goal?.id, 'rwd-yemek');
    expect(vm.goalChosen, isFalse);
    vm.dispose();
  });

  test('son 7 günün ve günün kazancı; hareket okunamazsa yazılmaz', () async {
    final now = DateTime.now();
    when(() => repo.pointMovements(page: any(named: 'page'))).thenAnswer(
      (_) async => Success(
        PointMovementPage(
          items: [
            PointMovement(id: 'm1', type: PointMovementType.earn, amount: 4900, at: now.subtract(const Duration(days: 1))),
            PointMovement(id: 'm2', type: PointMovementType.spend, amount: -8000, at: now.subtract(const Duration(days: 2))),
            PointMovement(id: 'm3', type: PointMovementType.earn, amount: 2100, at: now.subtract(const Duration(days: 3))),
          ],
        ),
      ),
    );
    final vm = MarketViewModel(repo);
    await vm.load();
    await pumpEventQueue();
    // 7.000 / 7 gün = günde 1.000.
    expect(vm.pace, 1000);
    expect(vm.weekEarned, 7000);
    vm.dispose();

    when(() => repo.pointMovements(page: any(named: 'page'))).thenAnswer((_) async => const Failure(NetworkException()));
    final other = MarketViewModel(repo);
    await other.load();
    await pumpEventQueue();
    expect(other.pace, isNull);
    expect(other.weekEarned, isNull);
    other.dispose();
  });

  test('mock: pazar açık mı diye sorulmaz, "Yakında" yok', () async {
    final vm = MarketViewModel(repo);
    await vm.load();
    expect(vm.soon, isFalse);
    verifyNever(() => repo.giftMarketEnabled());
    vm.dispose();
  });

  group('canlı', () {
    late ApiBackend backend;

    setUp(() {
      backend = ApiConfig.backend;
      ApiConfig.backend = ApiBackend.live;
    });

    tearDown(() => ApiConfig.backend = backend);

    const closed = Failure<BuanMarket>(MaintenanceException(code: 'hediye.kapali'));

    test('pazar açık: katalog ve hediye bakiyesi', () async {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
      final vm = MarketViewModel(repo);
      await vm.load();
      expect(vm.soon, isFalse);
      expect(vm.state, isA<ViewSuccess<BuanMarket>>());
      expect(vm.hasBalance, isTrue);
      verify(() => repo.loadGiftBalance()).called(1);
      vm.dispose();
    });

    test('pazar kapalı (`hediye-pazari` etkin değil, 503 hediye.kapali): hata değil, sayfa kapanır', () async {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => repo.market()).thenAnswer((_) async => closed);
      final vm = MarketViewModel(repo);
      await vm.load();
      expect(vm.soon, isTrue);
      vm.dispose();
    });

    test('yenilerken kapalı hâl korunur (iskelete dönmez); pazar açılınca katalog', () async {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => repo.market()).thenAnswer((_) async => closed);
      final vm = MarketViewModel(repo);
      await vm.load();
      final seen = <bool>[];
      vm.addListener(() => seen.add(vm.soon));
      await vm.refresh();
      expect(seen, [true, true]);
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
      when(() => repo.market()).thenAnswer((_) async => Success(market));
      await vm.refresh();
      expect(vm.soon, isFalse);
      expect(vm.state, isA<ViewSuccess<BuanMarket>>());
      vm.dispose();
    });

    test('bayrak açık görünse de katalog 503 hediye.kapali dönerse sayfa kapanır', () async {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
      when(() => repo.market()).thenAnswer((_) async => closed);
      final vm = MarketViewModel(repo);
      await vm.load();
      expect(vm.soon, isTrue);
      vm.dispose();
    });

    test('bağlantı yoksa kapanmaz, çevrimdışı hatası', () async {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => repo.market()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = MarketViewModel(repo);
      await vm.load();
      expect(vm.soon, isFalse);
      expect((vm.state as ViewError<BuanMarket>).isOffline, isTrue);
      vm.dispose();
    });
  });
}
