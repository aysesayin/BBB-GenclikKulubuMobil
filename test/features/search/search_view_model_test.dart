import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_response.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_result.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/search_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/search/view_model/search_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockSearchRepository extends Mock implements SearchRepository {}

const _plc = SearchResult(id: 'plc-1', type: SearchResultType.place, title: 'Teferrüç İstasyonu', category: 'tesis');
const _evt = SearchResult(id: 'evt-1', type: SearchResultType.event, title: 'Teleferikle Uludağ Gezisi', category: 'etkinlik');

const _response = SearchResponse(
  groups: [
    SearchGroupData(category: 'tesis', total: 7, items: [_plc]),
    SearchGroupData(category: 'etkinlik', total: 1, items: [_evt]),
  ],
);

SearchResult _p(int i) => SearchResult(id: 'p$i', type: SearchResultType.place, title: 'Yer $i', category: 'tesis');

void main() {
  late _MockSearchRepository repo;

  setUp(() {
    repo = _MockSearchRepository();
    when(() => repo.grouped(any(), category: any(named: 'category'), offset: any(named: 'offset'), countAsPage: any(named: 'countAsPage')))
        .thenAnswer((_) async => const Success(_response));
    when(() => repo.reportClick(query: any(named: 'query'), category: any(named: 'category'), countAsPage: any(named: 'countAsPage')))
        .thenAnswer((_) async {});
    when(() => repo.recentSearches()).thenReturn(['Yüzme kursu']);
    when(() => repo.popularTags()).thenAnswer((_) async => const Success(['Teleferik', 'Konser']));
    when(() => repo.addRecent(any())).thenAnswer((i) async => [i.positionalArguments.first as String, 'Yüzme kursu']);
    when(() => repo.removeRecent(any())).thenAnswer((_) async => const []);
    when(() => repo.clearRecent()).thenAnswer((_) async {});
  });

  test('init son aramaları ve sık arananları yükler', () async {
    final vm = SearchViewModel(repo);
    await vm.init();
    expect(vm.recent, ['Yüzme kursu']);
    expect(vm.popular, ['Teleferik', 'Konser']);
  });

  testWidgets('250 ms debounce: hızlı yazımda tek istek, öneri raporda sayılmaz', (tester) async {
    final vm = SearchViewModel(repo);
    vm.onQueryChanged('T');
    await tester.pump(const Duration(milliseconds: 100));
    vm.onQueryChanged('Teleferik');
    await tester.pump(const Duration(milliseconds: 249));
    verifyNever(() => repo.grouped(any(), countAsPage: any(named: 'countAsPage')));
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pump();
    verify(() => repo.grouped('Teleferik', countAsPage: false)).called(1);
    expect(vm.results, isA<ViewSuccess<SearchResponse>>());
  });

  test('sekmeler sunucunun gruplarından, rozet grup toplamı', () async {
    final vm = SearchViewModel(repo);
    await vm.submit('teleferik');
    expect(vm.categories, ['tesis', 'etkinlik']);
    expect(vm.countFor(null), 8);
    expect(vm.countFor('tesis'), 7);
    expect(vm.countFor('sss'), 0);
    expect(vm.groups.map((g) => g.category), ['tesis', 'etkinlik']);
  });

  test('submit niyet=SAYFA ile bir kez sayılır, aynı sorgu ikinci kez sayılmaz', () async {
    final vm = SearchViewModel(repo);
    await vm.submit('Konser');
    verify(() => repo.grouped('Konser', countAsPage: true)).called(1);
    verify(() => repo.addRecent('Konser')).called(1);
    expect(vm.recent.first, 'Konser');
    await vm.submit('Konser');
    verify(() => repo.grouped('Konser', countAsPage: false)).called(1);
  });

  test('sekme seçimi kategori ile sayfa ister; daha fazlası atla ile', () async {
    when(() => repo.grouped('teleferik', category: 'tesis', offset: 0)).thenAnswer(
      (_) async => Success(SearchResponse(groups: [SearchGroupData(category: 'tesis', total: 7, items: [for (var i = 0; i < 4; i++) _p(i)])])),
    );
    when(() => repo.grouped('teleferik', category: 'tesis', offset: 4)).thenAnswer(
      (_) async => Success(SearchResponse(groups: [SearchGroupData(category: 'tesis', total: 7, items: [for (var i = 3; i < 7; i++) _p(i)])])),
    );
    final vm = SearchViewModel(repo);
    await vm.submit('teleferik');
    await vm.selectCategory('tesis');
    expect(vm.groups.single.items.length, 4);
    expect(vm.canLoadMore, isTrue);
    await vm.loadMore();
    expect(vm.groups.single.items.map((e) => e.id), ['p0', 'p1', 'p2', 'p3', 'p4', 'p5', 'p6'], reason: 'tekrar eden öğe atılır');
    expect(vm.canLoadMore, isFalse);
    await vm.selectCategory(null);
    expect(vm.groups.length, 2);
  });

  test('sekmede sayfa alınamazsa kaydırma hemen yeniden istemez; boş sayfa sekmenin sonudur', () async {
    when(() => repo.grouped('teleferik', category: 'tesis', offset: 0)).thenAnswer(
      (_) async => Success(SearchResponse(groups: [SearchGroupData(category: 'tesis', total: 9, items: [for (var i = 0; i < 4; i++) _p(i)])])),
    );
    when(() => repo.grouped('teleferik', category: 'tesis', offset: 4)).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = SearchViewModel(repo);
    await vm.submit('teleferik');
    await vm.selectCategory('tesis');
    await vm.loadMore();
    await vm.loadMore();
    verify(() => repo.grouped('teleferik', category: 'tesis', offset: 4)).called(1);

    // Sekmeyi yeniden açmak beklemeyi kaldırır; sunucu sayacı fazla gösterse de boş sayfadan sonra sorulmaz.
    when(() => repo.grouped('teleferik', category: 'tesis', offset: 4)).thenAnswer(
      (_) async => Success(SearchResponse(groups: [SearchGroupData(category: 'tesis', total: 9, items: [_p(3)])])),
    );
    await vm.selectCategory(null);
    await vm.selectCategory('tesis');
    await vm.loadMore();
    expect(vm.canLoadMore, isFalse);
    await vm.loadMore();
    verify(() => repo.grouped('teleferik', category: 'tesis', offset: 4)).called(1);
  });

  test('sonuca dokunma: yazarken gelen öneriden doğrudan → niyet SAYFA; sayılmış sorguda niyetsiz', () async {
    final vm = SearchViewModel(repo, debounce: Duration.zero);
    vm.onQueryChanged('tele');
    await Future<void>.delayed(Duration.zero);
    vm.onResultTap(_evt);
    verify(() => repo.reportClick(query: 'tele', category: 'etkinlik', countAsPage: true)).called(1);
    vm.onResultTap(_plc);
    verify(() => repo.reportClick(query: 'tele', category: 'tesis', countAsPage: false)).called(1);
  });

  testWidgets('temizle → boşta, bekleyen debounce iptal', (tester) async {
    final vm = SearchViewModel(repo);
    vm.onQueryChanged('Tele');
    vm.clear();
    await tester.pump(const Duration(seconds: 1));
    verifyNever(() => repo.grouped(any(), countAsPage: any(named: 'countAsPage')));
    expect(vm.hasQuery, isFalse);
    expect(vm.results, isA<ViewIdle<SearchResponse>>());
  });

  test('eski yanıt yeni sorgunun üzerine yazmaz', () async {
    final vm = SearchViewModel(repo, debounce: Duration.zero);
    when(() => repo.grouped('a', countAsPage: true)).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return const Success(SearchResponse.empty);
    });
    final first = vm.submit('a');
    await vm.submit('Şehir');
    await first;
    expect(vm.countFor(null), 8);
  });

  test('hata → ViewError', () async {
    when(() => repo.grouped(any(), countAsPage: any(named: 'countAsPage'))).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = SearchViewModel(repo);
    await vm.submit('x');
    expect(vm.results, isA<ViewError<SearchResponse>>());
  });

  test('son arama silme ve hepsini temizleme', () async {
    final vm = SearchViewModel(repo);
    await vm.init();
    await vm.removeRecent('Yüzme kursu');
    expect(vm.recent, isEmpty);
    await vm.clearRecent();
    verify(() => repo.clearRecent()).called(1);
  });

  test('boş sonuç → "Bunu mu demek istedin" önerisi', () async {
    final vm = SearchViewModel(repo);
    await vm.init();
    expect(vm.suggestion, isNull);
    when(() => repo.grouped('Telefrik', countAsPage: true)).thenAnswer((_) async => const Success(SearchResponse.empty));
    await vm.submit('Telefrik');
    expect(vm.countFor(null), 0);
    expect(vm.suggestion, 'Teleferik');
    await vm.submit('Tiyatro');
    expect(vm.suggestion, isNull, reason: 'sonuç varken öneri yok');
  });

  test('suggestionFor: normalize içerme ve Levenshtein eşiği', () {
    const c = ['Teleferik', 'Konser', 'Kamp', 'Uludağ'];
    expect(SearchViewModel.suggestionFor('tele', c), 'Teleferik');
    expect(SearchViewModel.suggestionFor('KONSR', c), 'Konser');
    expect(SearchViewModel.suggestionFor('kamb', c), 'Kamp');
    expect(SearchViewModel.suggestionFor('uludag', c), 'Uludağ');
    expect(SearchViewModel.suggestionFor('ab', c), isNull, reason: '< 3 harf');
    expect(SearchViewModel.suggestionFor('Konser', c), isNull, reason: 'birebir aynı aday önerilmez');
    expect(SearchViewModel.levenshtein('kitten', 'sitting'), 3);
  });

  test('mock grup kodu türden türetilir (ödül → fırsat, kurs → spor okulu)', () {
    expect(SearchCategories.of(const SearchResult(id: 'r', type: SearchResultType.reward, title: 'x')), 'firsat');
    expect(SearchCategories.of(const SearchResult(id: 'k', type: SearchResultType.program, title: 'x')), 'spor-okulu');
    expect(SearchCategories.of(_plc), 'tesis');
  });

  test('mock search.json modele çözülür', () {
    final json = jsonDecode(File('assets/mock/search.json').readAsStringSync()) as Map<String, dynamic>;
    final items = ((json['data'] as Map)['items'] as List).map((e) => SearchResult.fromJson(e as Map<String, dynamic>)).toList();
    expect(items.where((i) => i.type == SearchResultType.program).map((i) => i.id), ['itm-mihrapli-kurs']);
  });
}
