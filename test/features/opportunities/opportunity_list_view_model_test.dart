import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/opportunity.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/view_model/opportunity_list_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'opp_fixtures.dart';

void main() {
  setUpAll(() => registerFallbackValue(OpportunityFilter.nearby));

  late MockOpportunityRepository repo;

  void stubList(List<Opportunity> items, {int page = 1, int total = 4, int pageSize = 20}) {
    when(
      () => repo.list(
        category: any(named: 'category'),
        filter: any(named: 'filter'),
        page: page,
      ),
    ).thenAnswer(
      (_) async => Success(
        items,
        meta: PageMeta(page: page, pageSize: pageSize, total: total),
      ),
    );
  }

  setUp(() {
    (repo, _) = mockRepo();
    when(() => repo.categories()).thenAnswer((_) async => const Success([OpportunityCategory(id: 'cat-ulasim', label: 'Ulaşım')]));
    stubList(demoList);
  });

  OpportunityListViewModel build() => OpportunityListViewModel(repo, clock: () => testNow);

  test('yükleme: liste ve kategoriler gelir', () async {
    final vm = build();
    await vm.load();
    await Future<void>.delayed(Duration.zero);
    expect(vm.state, isA<ViewSuccess<List<Opportunity>>>());
    expect(vm.visible, hasLength(4));
    expect(vm.categories.single.id, 'cat-ulasim');
    expect(vm.count, 4);
  });

  test('yeniden açılınca ilk sayfa bellekten hemen çizilir, taze yanıt yerini alır', () async {
    await build().load();
    final fresh = Completer<ApiResult<List<Opportunity>>>();
    when(() => repo.list(category: any(named: 'category'), filter: any(named: 'filter'), page: 1)).thenAnswer((_) => fresh.future);
    final vm = build();
    final loading = vm.load();
    expect(vm.state, isA<ViewSuccess<List<Opportunity>>>());
    expect(vm.visible, hasLength(4));
    expect(vm.hasMore, isFalse);
    fresh.complete(Success(demoList.take(2).toList()));
    await loading;
    expect(vm.visible, hasLength(2));
  });

  test('liste ekranı cüzdanı (Fırsatlarım) okumaz', () async {
    final vm = build();
    await vm.load();
    await Future<void>.delayed(Duration.zero);
    verifyNever(() => repo.mine());
  });

  test('filtreler istemcide de uygulanır', () async {
    final vm = build();
    await vm.load();

    vm.toggleFilter(OpportunityFilter.favorites);
    await Future<void>.delayed(Duration.zero);
    expect(vm.visible.map((o) => o.id), ['opp-burulas']);

    vm.toggleFilter(OpportunityFilter.ending);
    await Future<void>.delayed(Duration.zero);
    expect(vm.visible.map((o) => o.id), ['opp-extrempark', 'opp-kafe']);

    vm.toggleFilter(OpportunityFilter.nearby);
    await Future<void>.delayed(Duration.zero);
    expect(vm.visible.map((o) => o.id), ['opp-kafe', 'opp-kitapduragi', 'opp-extrempark']);

    vm.toggleFilter(OpportunityFilter.nearby); // aynı filtre → kaldır
    await Future<void>.delayed(Duration.zero);
    expect(vm.filter, isNull);

    vm.selectCategory('cat-kitap');
    await Future<void>.delayed(Duration.zero);
    expect(vm.visible.single.id, 'opp-kitapduragi');
    verify(() => repo.list(category: 'cat-kitap', filter: null, page: 1)).called(1);
  });

  test('kategoriler kullanım sırasına göre; seçiliye tekrar dokunmak kaldırır', () async {
    when(() => repo.categories()).thenAnswer(
      (_) async => const Success([
        OpportunityCategory(id: 'cat-kitap', label: 'Kitap', usageRank: 5),
        OpportunityCategory(id: 'cat-ulasim', label: 'Ulaşım', usageRank: 1),
        OpportunityCategory(id: 'cat-yemek', label: 'Yemek', usageRank: 2),
      ]),
    );
    final vm = build();
    await vm.load();
    await Future<void>.delayed(Duration.zero);
    expect(vm.categories.map((c) => c.id), ['cat-ulasim', 'cat-yemek', 'cat-kitap']);

    vm.selectCategory('cat-kitap');
    await Future<void>.delayed(Duration.zero);
    expect(vm.category, 'cat-kitap');
    vm.selectCategory('cat-kitap');
    await Future<void>.delayed(Duration.zero);
    expect(vm.category, isNull, reason: 'tekrar dokunuş temizler');
    expect(vm.visible, hasLength(4));
  });

  group('arama', () {
    void stubSearch(String text, List<Opportunity> items) => when(
      () => repo.list(
        category: any(named: 'category'),
        filter: any(named: 'filter'),
        search: text,
        page: 1,
      ),
    ).thenAnswer((_) async => Success(items));

    test('yazma durunca bir kez sorar, "Ara" beklemez; sonuç bellekte tutulmaz', () async {
      stubSearch('kitap', [opp('a')]);
      final vm = build();
      await vm.load();
      vm
        ..setSearch('kit')
        ..setSearch(' kitap ');
      expect(vm.search, isEmpty);
      await Future<void>.delayed(OpportunityListViewModel.searchDelay + const Duration(milliseconds: 50));
      expect(vm.search, 'kitap');
      expect(vm.visible.map((o) => o.id), ['a']);
      verify(() => repo.list(category: any(named: 'category'), filter: any(named: 'filter'), search: 'kitap', page: 1)).called(1);

      vm.setSearch('', now: true);
      await Future<void>.delayed(Duration.zero);
      expect(vm.visible, hasLength(4));
      vm.setSearch('kitap', now: true);
      expect(vm.state, isA<ViewLoading<List<Opportunity>>>());
    });

    test('en çok 100 karakter; "Tüm fırsatlar" aramayı da temizler', () async {
      final long = 'a' * 100;
      stubSearch(long, const []);
      final vm = build();
      await vm.load();
      vm.setSearch('${long}bbb', now: true);
      await Future<void>.delayed(Duration.zero);
      expect(vm.search, long);
      expect(vm.isEmpty, isTrue);
      vm.clearFilters();
      await Future<void>.delayed(Duration.zero);
      expect(vm.search, isEmpty);
      expect(vm.visible, hasLength(4));
    });
  });

  test('Popüler: sıra sunucudan, liste daralmaz', () async {
    final vm = build();
    await vm.load();
    vm.toggleFilter(OpportunityFilter.popular);
    await Future<void>.delayed(Duration.zero);
    expect(vm.visible, hasLength(4));
    verify(() => repo.list(category: null, filter: OpportunityFilter.popular, page: 1)).called(1);
  });

  test('favoriler boşsa isEmpty', () async {
    stubList([opp('a'), opp('b')], total: 2);
    final vm = build();
    await vm.load();
    vm.toggleFilter(OpportunityFilter.favorites);
    await Future<void>.delayed(Duration.zero);
    expect(vm.isEmpty, isTrue);
  });

  test('favori iyimser güncellenir, hata olursa geri alınır', () async {
    final vm = build();
    await vm.load();
    when(() => repo.setFavorite('opp-kafe', value: true)).thenAnswer((_) async => const Success(null));
    expect(await vm.toggleFavorite('opp-kafe'), isNull);
    expect(vm.items.firstWhere((o) => o.id == 'opp-kafe').isFavorite, isTrue);

    when(() => repo.setFavorite('opp-kitapduragi', value: true)).thenAnswer((_) async => const Failure(NetworkException()));
    final future = vm.toggleFavorite('opp-kitapduragi');
    expect(vm.items.firstWhere((o) => o.id == 'opp-kitapduragi').isFavorite, isTrue, reason: 'önce iyimser');
    expect(await future, isA<NetworkException>());
    expect(vm.items.firstWhere((o) => o.id == 'opp-kitapduragi').isFavorite, isFalse);
  });

  test('detaydaki favori olayı listeye yansır', () async {
    final (r, events) = mockRepo();
    repo = r;
    when(() => repo.categories()).thenAnswer((_) async => const Success(<OpportunityCategory>[]));
    stubList(demoList);
    final vm = build();
    await vm.load();
    events.add(const FavoriteChanged('opp-kafe', isFavorite: true));
    await Future<void>.delayed(Duration.zero);
    expect(vm.items.firstWhere((o) => o.id == 'opp-kafe').isFavorite, isTrue);
  });

  test('sonsuz kaydırma: sonraki sayfa eklenir, tekrarlar ayıklanır', () async {
    stubList(demoList.take(2).toList(), total: 4, pageSize: 2);
    stubList([demoList[1], ...demoList.skip(2)], page: 2, total: 4, pageSize: 2);
    final vm = build();
    await vm.load();
    expect(vm.hasMore, isTrue);
    expect(vm.count, 4, reason: 'sunucu toplamı');
    await vm.loadMore();
    expect(vm.items.map((o) => o.id), ['opp-burulas', 'opp-extrempark', 'opp-kitapduragi', 'opp-kafe']);
    expect(vm.hasMore, isFalse);
    await vm.loadMore();
    verify(
      () => repo.list(
        category: any(named: 'category'),
        filter: any(named: 'filter'),
        page: 2,
      ),
    ).called(1);
  });

  test('sayfa alınamazsa kaydırma yeniden istemez; Tekrar dene ister', () async {
    stubList(demoList.take(2).toList(), total: 4, pageSize: 2);
    when(() => repo.list(category: any(named: 'category'), filter: any(named: 'filter'), page: 2))
        .thenAnswer((_) async => const Failure(NetworkException()));
    final vm = build();
    await vm.load();
    await vm.loadMore();
    expect(vm.loadMoreFailed, isTrue);
    await vm.loadMore();
    await vm.loadMore();
    verify(() => repo.list(category: any(named: 'category'), filter: any(named: 'filter'), page: 2)).called(1);

    stubList(demoList.skip(2).toList(), page: 2, total: 4, pageSize: 2);
    await vm.loadMore(retry: true);
    expect(vm.loadMoreFailed, isFalse);
    expect(vm.items, hasLength(4));
  });

  test('sayfa yüklenirken yenileme: eski istek bayrağı kilitlemez, sonraki loadMore çalışır', () async {
    stubList(demoList.take(2).toList(), total: 4, pageSize: 2);
    final slow = Completer<ApiResult<List<Opportunity>>>();
    when(
      () => repo.list(
        category: any(named: 'category'),
        filter: any(named: 'filter'),
        page: 2,
      ),
    ).thenAnswer((_) => slow.future);
    final vm = build();
    await vm.load();
    final stale = vm.loadMore();
    expect(vm.loadingMore, isTrue);

    await vm.refresh();
    expect(vm.loadingMore, isFalse);

    stubList(demoList.skip(2).toList(), page: 2, total: 4, pageSize: 2);
    await vm.loadMore();
    expect(vm.items.map((o) => o.id), ['opp-burulas', 'opp-extrempark', 'opp-kitapduragi', 'opp-kafe']);

    // Geç gelen eski sayfa yeni durumu bozmaz.
    slow.complete(Success([opp('x')], meta: const PageMeta(page: 2, pageSize: 2, total: 4)));
    await stale;
    expect(vm.items, hasLength(4));
    expect(vm.loadingMore, isFalse);
  });

  test('hata + önbellek → çevrimdışı içerik', () async {
    when(
      () => repo.list(
        category: any(named: 'category'),
        filter: any(named: 'filter'),
        page: 1,
      ),
    ).thenAnswer((_) async => Failure(const NetworkException(), cached: demoList));
    final vm = build();
    await vm.load();
    expect(vm.state, isA<ViewError<List<Opportunity>>>());
    expect(vm.visible, hasLength(4));
  });
}
