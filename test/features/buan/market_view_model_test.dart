import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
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

  test('yükler; büyük ödülü bulur', () async {
    final vm = MarketViewModel(repo);
    await vm.load();
    expect(vm.visibleItems, hasLength(3));
    expect(vm.featured?.id, 'rwd-kapadokya');
    expect(vm.categories, hasLength(2));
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
    vm.selectCategory(null);
    expect(vm.visibleItems, hasLength(3));
  });

  test('"Bakiyen yetiyor" yalnız alınabilenleri gösterir; temizle sıfırlar', () async {
    final vm = MarketViewModel(repo);
    await vm.load();
    vm.setAffordableOnly(true);
    expect(vm.visibleItems.map((r) => r.id), ['rwd-teleferik']);
    expect(vm.canAfford(market.items[1]), isFalse);
    vm.selectCategory('travel');
    expect(vm.visibleItems, isEmpty);
    vm.clearFilters();
    expect(vm.affordableOnly, isFalse);
    expect(vm.categoryId, isNull);
    expect(vm.visibleItems, hasLength(3));
  });

  test('bakiye düşünce uygunluk güncellenir', () async {
    final vm = MarketViewModel(repo);
    await vm.load();
    vm.setAffordableOnly(true);
    repo.balanceNotifier.value = 1000;
    expect(vm.visibleItems, isEmpty);
    vm.dispose();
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
