import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/features/services/sports_school/view_model/sports_school_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/view_model/tennis_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

void main() {
  late MockFacilityRepository repo;

  const catalog = SportsCatalog(
    terms: [
      SportTerm(id: 'guz', label: 'Güz'),
      SportTerm(id: 'kis', label: 'Kış'),
    ],
    ageGroups: [
      AgeGroup(id: 'a6', label: '6–9'),
      AgeGroup(id: 'a10', label: '10–14'),
    ],
    branches: [
      SportBranch(
        id: 'yuzme',
        name: 'Yüzme',
        offers: [
          BranchOffer(termId: 'guz', ageGroupId: 'a6', itemId: 'itm-y-1', left: 12),
          BranchOffer(termId: 'kis', ageGroupId: 'a10', itemId: 'itm-y-2', left: 0),
        ],
      ),
      SportBranch(
        id: 'judo',
        name: 'Judo',
        offers: [BranchOffer(termId: 'guz', ageGroupId: 'a6', itemId: 'itm-j-1', left: 2)],
      ),
    ],
  );

  setUp(() {
    LoadableViewModel.clearMemo(); // ekran bellek kaydı testler arasında taşınmasın
    repo = MockFacilityRepository();
    when(() => repo.sportsCatalog()).thenAnswer((_) async => const Success(catalog));
  });

  group('SportsSchoolViewModel', () {
    test('en çok branşta grubu olan dönem ve tüm yaşlar seçilir; branş grupları filtrelenir', () async {
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      expect(vm.termId, 'guz');
      expect(vm.ageGroupId, isNull);
      final tiles = vm.branches;
      expect(tiles.map((t) => t.offer?.itemId), ['itm-y-1', 'itm-j-1']);
      expect(tiles.map((t) => t.level), [QuotaLevel.plenty, QuotaLevel.last]);
    });

    test('filtre değişince grup yoksa none, kontenjan 0 ise full', () async {
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      vm.selectTerm('kis');
      vm.selectAgeGroup('a10');
      expect(vm.branches.map((t) => t.level), [QuotaLevel.full, QuotaLevel.none]);
    });

    test('seçicide yalnız grubu olan dönemler, üst döneme göre gruplu; varsayılan en çok branşlı dönem', () async {
      // Satranç paketi ve 5. Dönem aynı gün başlar: çok branşlı olan önce.
      final sameDay = DateTime(2027, 1, 30);
      when(() => repo.sportsCatalog()).thenAnswer(
        (_) async => Success(
          SportsCatalog(
            terms: [
              const SportTerm(id: 'ust', label: '2026-2027 Kış Spor Okulları'),
              const SportTerm(id: 'd6', label: '6. Dönem', group: 'Kış Spor Okulları'),
              const SportTerm(id: 'y5', label: '5. Dönem', group: 'Yetişkin Kış Sezonu'),
              SportTerm(id: 'sat', label: 'Satranç Paketi', group: 'Kış Spor Okulları', start: sameDay),
              SportTerm(id: 'd5', label: '5. Dönem', group: 'Kış Spor Okulları', start: sameDay),
            ],
            branches: const [
              SportBranch(id: 'yuzme', name: 'Yüzme', offers: [
                BranchOffer(termId: 'y5', ageGroupId: 'a', itemId: 'y1'),
                BranchOffer(termId: 'd5', ageGroupId: 'a', itemId: 'y2'),
              ]),
              SportBranch(id: 'judo', name: 'Judo', offers: [BranchOffer(termId: 'd5', ageGroupId: 'a', itemId: 'j1')]),
              SportBranch(id: 'satranc', name: 'Satranç', offers: [BranchOffer(termId: 'sat', ageGroupId: 'a', itemId: 's1')]),
            ],
          ),
        ),
      );
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      expect(vm.terms.map((t) => t.id), ['y5', 'sat', 'd5']);
      expect(vm.termId, 'd5');
      expect(vm.branchCountOf('d5'), 2);
      expect(vm.termGroups.map((g) => '${g.name}: ${g.terms.map((t) => t.id).join(',')}'), [
        'Kış Spor Okulları: d5,sat',
        'Yetişkin Kış Sezonu: y5',
      ]);
    });

    test('grubu olan branşlar önce; tüm yaşlarda en çok yeri kalan grup', () async {
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      vm.selectTerm('kis');
      expect(vm.branches.map((t) => (t.branch.id, t.offer?.itemId)), [('yuzme', 'itm-y-2'), ('judo', null)]);
      vm.selectTerm('guz');
      vm.selectAgeGroup('a10');
      expect(vm.branches.map((t) => t.level), [QuotaLevel.none, QuotaLevel.none]);
      vm.selectAgeGroup(null);
      expect(vm.branches.map((t) => t.offer?.itemId), ['itm-y-1', 'itm-j-1']);
    });

    test('program birden çok yaş grubuna düşse de bir kez; birden çok tesis seçenek olur', () async {
      when(() => repo.sportsCatalog()).thenAnswer(
        (_) async => const Success(
          SportsCatalog(
            terms: [SportTerm(id: 'd5', label: '5. Dönem')],
            ageGroups: [AgeGroup(id: 'a7', label: '7–9'), AgeGroup(id: 'a10', label: '10–12')],
            branches: [
              SportBranch(id: 'gures', name: 'Güreş', offers: [
                BranchOffer(termId: 'd5', ageGroupId: 'a7', itemId: 'g1', left: 30, facility: 'Vakıf Bera'),
                BranchOffer(termId: 'd5', ageGroupId: 'a10', itemId: 'g1', left: 30, facility: 'Vakıf Bera'),
                BranchOffer(termId: 'd5', ageGroupId: 'a10', itemId: 'g2', facility: 'Acemler'),
                BranchOffer(termId: 'd5', ageGroupId: 'a10', itemId: 'g3', left: 12, facility: 'Millet'),
              ]),
              SportBranch(id: 'judo', name: 'Judo', offers: [
                BranchOffer(termId: 'd5', ageGroupId: 'a7', itemId: 'j1', left: 5, sessionSale: false),
              ]),
            ],
          ),
        ),
      );
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      final gures = vm.branches.first;
      expect(gures.offer?.itemId, 'g1');
      expect(gures.choices.map((o) => o.itemId), ['g3', 'g1', 'g2'], reason: 'yeri olanlar önce, sonra tesis adı');
      expect(vm.branches.last.choices.single.sessionSale, isFalse);
      vm.selectAgeGroup('a7');
      expect(vm.branches.first.choices.map((o) => o.itemId), ['g1']);
    });

    test('dönemin yaş grupları; seçili yaş yeni dönemde yoksa tüm yaşlara dönülür', () async {
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      expect(vm.termAgeGroups.map((a) => a.id), ['a6']);
      vm.selectTerm('kis');
      vm.selectAgeGroup('a10');
      expect(vm.ageGroup?.label, '10–14');
      vm.selectTerm('guz');
      expect(vm.ageGroupId, isNull);
    });

    test('sekme değişimi', () async {
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      vm.setTab(1);
      expect(vm.tab, 1);
    });

    test('Tenis kısayolundan gelince Tenis sekmesi açık', () {
      expect(SportsSchoolViewModel(repo).tab, 0);
      expect(SportsSchoolViewModel(repo, initialTab: 1).tab, 1);
    });

    test('diskteki son katalog yanıt beklenmeden çizilir, süzgeçler seçili', () async {
      final pending = Completer<ApiResult<SportsCatalog>>();
      when(() => repo.sportsCatalog()).thenAnswer((_) => pending.future);
      when(() => repo.cachedSportsCatalog()).thenReturn(catalog);
      final vm = SportsSchoolViewModel(repo);
      final loading = vm.load();
      expect(vm.state, isA<ViewSuccess<SportsCatalog>>());
      expect((vm.termId, vm.ageGroupId), ('guz', null));
      expect(vm.branches.map((t) => t.offer?.itemId), ['itm-y-1', 'itm-j-1']);
      pending.complete(const Success(catalog));
      await loading;
      expect(vm.state, isA<ViewSuccess<SportsCatalog>>());
    });

    test('ekran yeniden açılınca son katalog bellekten gelir', () async {
      await SportsSchoolViewModel(repo).load();
      clearInteractions(repo);
      final pending = Completer<ApiResult<SportsCatalog>>();
      when(() => repo.sportsCatalog()).thenAnswer((_) => pending.future);
      final vm = SportsSchoolViewModel(repo);
      unawaited(vm.load());
      expect(vm.state.dataOrNull, catalog);
      verifyNever(() => repo.cachedSportsCatalog());
      pending.complete(const Success(catalog));
    });

    test('quotaLevelOf eşikleri', () {
      expect(quotaLevelOf(null), QuotaLevel.none);
      expect(quotaLevelOf(0), QuotaLevel.full);
      expect(quotaLevelOf(3), QuotaLevel.last);
      expect(quotaLevelOf(4), QuotaLevel.plenty);
    });

    test('hata → ViewError', () async {
      when(() => repo.sportsCatalog()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = SportsSchoolViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewError<SportsCatalog>>());
      expect(vm.branches, isEmpty);
    });
  });

  group('TennisViewModel', () {
    const products = [
      TennisProduct(id: 't1', itemId: 'itm-t1', name: 'Özel ders'),
      TennisProduct(id: 't2', itemId: 'itm-t2', name: 'Takım alt yapı', ageGroupIds: ['a6', 'a10']),
      TennisProduct(id: 't3', itemId: 'itm-t3', name: 'Yetişkin kursu', ageGroupIds: ['yetiskin']),
    ];

    test('yaş grubuna göre görünür ürünler', () async {
      when(() => repo.tennisProducts()).thenAnswer((_) async => const Success(products));
      final vm = TennisViewModel(repo);
      await vm.load();
      expect(vm.visible('a6').map((p) => p.id), ['t1', 't2']);
      expect(vm.visible('yetiskin').map((p) => p.id), ['t1', 't3']);
      expect(vm.visible(null), hasLength(3));
    });

    test('diskteki son liste hemen çizilir; yaş süzgeci yalnız yaşa bağlı ürün varsa', () async {
      final pending = Completer<ApiResult<List<TennisProduct>>>();
      when(() => repo.tennisProducts()).thenAnswer((_) => pending.future);
      when(() => repo.cachedTennisProducts()).thenReturn(products);
      final vm = TennisViewModel(repo);
      final loading = vm.load();
      expect(vm.visible(null), hasLength(3));
      expect(vm.hasAgeGroups, isTrue);
      pending.complete(const Success([TennisProduct(id: 'k', itemId: 'itm-k', name: 'Açık Kort')]));
      await loading;
      expect(vm.hasAgeGroups, isFalse);
    });

    test('boş liste → ViewEmpty', () async {
      when(() => repo.tennisProducts()).thenAnswer((_) async => const Success(<TennisProduct>[]));
      final vm = TennisViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewEmpty<List<TennisProduct>>>());
    });
  });
}
