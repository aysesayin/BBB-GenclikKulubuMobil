import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/features/services/pool/view_model/pool_filters.dart';
import 'package:bbb_genclik_kulubu_app/features/services/pool/view_model/pools_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

void main() {
  late MockFacilityRepository repo;

  const catalog = PoolCatalog(
    items: [
      Pool(id: 'fac-fethiye', name: 'Fethiye'),
      Pool(id: 'fac-mihrapli', name: 'Mihraplı'),
    ],
  );
  const fethiye = [ServiceItem(id: 'itm-fethiye-gunluk', title: 'Günlük Giriş', price: 100)];
  const mihrapli = [ServiceItem(id: 'itm-mihrapli-kurs', title: 'Yüzme Kursu', price: 900, priceUnit: PriceUnit.term)];

  setUp(() {
    repo = MockFacilityRepository();
    when(() => repo.pools()).thenAnswer((_) async => const Success(catalog));
    when(() => repo.items('fac-fethiye')).thenAnswer((_) async => const Success(fethiye));
    when(() => repo.items('fac-mihrapli')).thenAnswer((_) async => const Success(mihrapli));
  });

  test('yüklenince ilk havuz seçilir ve hizmetleri gelir', () async {
    final vm = PoolsViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewSuccess<PoolCatalog>>());
    expect(vm.selectedPool?.name, 'Fethiye');
    expect(vm.items.dataOrNull, fethiye);
  });

  test('havuz değişince o havuzun hizmetleri yüklenir', () async {
    final vm = PoolsViewModel(repo);
    await vm.load();
    await vm.select('fac-mihrapli');
    expect(vm.selectedId, 'fac-mihrapli');
    expect(vm.items.dataOrNull, mihrapli);
    verify(() => repo.items('fac-mihrapli')).called(1);
  });

  test('aynı havuz tekrar seçilirse istek atılmaz', () async {
    final vm = PoolsViewModel(repo);
    await vm.load();
    await vm.select('fac-fethiye');
    verify(() => repo.items('fac-fethiye')).called(1);
  });

  test('boş hizmet listesi → ViewEmpty', () async {
    when(() => repo.items('fac-fethiye')).thenAnswer((_) async => const Success(<ServiceItem>[]));
    final vm = PoolsViewModel(repo);
    await vm.load();
    expect(vm.items, isA<ViewEmpty<List<ServiceItem>>>());
  });

  test('yeniden açılınca havuzlar ve hizmetler bellekten hemen çizilir; hizmetler havuz listesini beklemez', () async {
    await PoolsViewModel(repo).load();
    clearInteractions(repo);
    final pools = Completer<ApiResult<PoolCatalog>>();
    when(() => repo.pools()).thenAnswer((_) => pools.future);
    final vm = PoolsViewModel(repo);
    final loading = vm.load();
    expect(vm.state, isA<ViewSuccess<PoolCatalog>>());
    expect(vm.items.dataOrNull, fethiye);
    verify(() => repo.items('fac-fethiye')).called(1);
    pools.complete(const Success(catalog));
    await loading;
    verifyNever(() => repo.items(any()));
    expect(vm.items, isA<ViewSuccess<List<ServiceItem>>>());
  });

  test('bellekteki havuz yeni listede yoksa ilk havuzun hizmetleri istenir', () async {
    await PoolsViewModel(repo).load();
    clearInteractions(repo);
    when(() => repo.pools()).thenAnswer((_) async => const Success(PoolCatalog(items: [Pool(id: 'fac-mihrapli', name: 'Mihraplı')])));
    final vm = PoolsViewModel(repo);
    await vm.load();
    expect(vm.selectedId, 'fac-mihrapli');
    expect(vm.items.dataOrNull, mihrapli);
  });

  test('havuz listesi hatası → ViewError, hizmet isteği yok', () async {
    when(() => repo.pools()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = PoolsViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewError<PoolCatalog>>());
    verifyNever(() => repo.items(any()));
  });

  group('dönem ve yaş', () {
    const open = RegistrationStatus(code: RegistrationCode.open);
    final soon = RegistrationStatus(code: RegistrationCode.notYetOpen, salesStart: DateTime(2026, 12, 23, 10));
    ServiceItem item(String id, String term, {RegistrationStatus? reg, bool invited = false, int? min, int? max, int month = 1}) => ServiceItem(
          id: id,
          title: id,
          termId: term,
          termLabel: term,
          termStart: DateTime(2027, month, 26),
          termEnd: DateTime(2027, month + 1, 21),
          registration: reg,
          invited: invited,
          minAge: min,
          maxAge: max,
        );
    final gursu = [
      item('takim', '5. Dönem', invited: true, min: 8, max: 14),
      item('kapali', '5. Dönem', reg: const RegistrationStatus(code: RegistrationCode.salesEnded), min: 13),
      item('uye', '5. Dönem', reg: open, min: 13),
      item('okul', '5. Dönem', reg: open, min: 6, max: 13),
      item('uye-6', '6. Dönem', reg: soon, min: 13, month: 2),
      item('eski', '4. Dönem', reg: const RegistrationStatus(code: RegistrationCode.programStarted), min: 13, month: 0),
    ];

    setUp(() => when(() => repo.items('fac-fethiye')).thenAnswer((_) async => Success(gursu)));

    test('varsayılan dönem site gibi "Kaydı açık olanlar"; önce açıklar, antrenörün seçtikleri ayrı', () async {
      final vm = PoolsViewModel(repo);
      await vm.load();
      expect(vm.terms.map((t) => t.label), ['4. Dönem', '5. Dönem', '6. Dönem']);
      expect(vm.termKey, PoolsViewModel.openTerms);
      expect(vm.term, isNull);
      expect(vm.openCount, 2);
      expect(vm.offered.map((i) => i.id), ['uye', 'okul', 'kapali']);
      expect(vm.invited.map((i) => i.id), ['takim']);
      expect(vm.resultCount, 4);
    });

    test('dönemsiz program: kaydı açıksa "Kaydı açık olanlar"da, her durumda "Tüm dönemler"de; dönem seçilince yok', () async {
      ServiceItem termless(String id, RegistrationStatus reg) => ServiceItem(id: id, title: id, registration: reg, minAge: 13);
      final items = [
        ...gursu,
        termless('donemsiz-acik', open),
        termless('donemsiz-kapali', const RegistrationStatus(code: RegistrationCode.salesEnded)),
      ];
      when(() => repo.items('fac-fethiye')).thenAnswer((_) async => Success(items));
      final vm = PoolsViewModel(repo);
      await vm.load();
      expect(vm.terms.map((t) => t.label), ['4. Dönem', '5. Dönem', '6. Dönem']);
      expect(vm.openCount, 3);
      expect(vm.offered.map((i) => i.id), ['uye', 'okul', 'donemsiz-acik', 'kapali']);
      vm.selectTerm(PoolsViewModel.allTerms);
      expect(vm.resultCount, 8);
      vm.selectTerm('5. Dönem');
      expect(vm.resultCount, 4);
    });

    test('yalnız dönemsiz programı olan havuzda dönem kutusu yok, hepsi listede', () async {
      when(() => repo.items('fac-fethiye')).thenAnswer((_) async => const Success([ServiceItem(id: 'a', title: 'a', registration: open)]));
      final vm = PoolsViewModel(repo);
      await vm.load();
      expect(vm.terms, isEmpty);
      expect(vm.termKey, isNull);
      expect(vm.offered.map((i) => i.id), ['a']);
    });

    test('"Tüm dönemler" bütün programları gösterir, açılış şeridi yok', () async {
      final vm = PoolsViewModel(repo);
      await vm.load();
      vm.selectTerm(PoolsViewModel.allTerms);
      expect(vm.offered.map((i) => i.id), ['uye', 'okul', 'uye-6', 'kapali', 'eski']);
      expect(vm.nextOpening, isNull);
    });

    test('sonraki dönemin açılışı; o dönem seçilince açılış şeridi kalkar', () async {
      final vm = PoolsViewModel(repo);
      await vm.load();
      expect(vm.nextOpening?.label, '6. Dönem');
      expect(vm.nextOpening?.opensAt, DateTime(2026, 12, 23, 10));
      vm.selectTerm('6. Dönem');
      expect(vm.offered.map((i) => i.id), ['uye-6']);
      expect(vm.nextOpening, isNull);
    });

    test('yaş süzgeci tam sınırla eşleşir; yeni dönemde o sınır yoksa düşer', () async {
      final vm = PoolsViewModel(repo);
      await vm.load();
      expect(vm.ageRanges, [(min: 6, max: 13), (min: 8, max: 14), (min: 13, max: null)]);
      vm.selectAge((min: 6, max: 13));
      expect(vm.offered.map((i) => i.id), ['okul']);
      expect(vm.invited, isEmpty);
      vm.selectTerm('6. Dönem');
      expect(vm.age, isNull);
    });

    test('hiçbir dönem açık değilse açılacak dönem seçilir', () async {
      when(() => repo.items('fac-fethiye')).thenAnswer((_) async => Success(gursu.where((i) => i.id != 'uye' && i.id != 'okul').toList()));
      final vm = PoolsViewModel(repo);
      await vm.load();
      expect(vm.term?.label, '6. Dönem');
    });
  });

  group('site süzgeçleri (tür, cinsiyet, kontenjan, gün, saat, sıra)', () {
    const open = RegistrationStatus(code: RegistrationCode.open);
    ServiceItem item(
      String id,
      String type, {
      num price = 0,
      List<String> genders = const [],
      bool full = false,
      List<WeeklySlot> slots = const [],
      bool invited = false,
    }) => ServiceItem(
          id: id,
          title: id,
          shortTitle: type,
          price: price,
          termLabel: '5. Dönem',
          registration: invited ? null : open,
          invited: invited,
          genders: genders,
          full: full,
          slots: slots,
        );
    final items = [
      // Hafta içi öğle + akşam, kadın ve erkek seansları.
      item('uye', 'Yüzme Bilen Üye', price: 500, genders: ['ERKEK', 'KADIN'], slots: [
        const WeeklySlot(day: 2, start: '12:30'),
        const WeeklySlot(day: 2, start: '20:00'),
      ]),
      // Hafta sonu sabah, dolu.
      item('kurs', 'Yüzme Bilmeyen Kurs', price: 600, genders: ['ERKEK', 'KADIN'], full: true, slots: [
        const WeeklySlot(day: 6, start: '08:00'),
      ]),
      // Ücretsiz, karışık, cumartesi akşam.
      item('engelli', 'Engelli Saati', genders: ['KARISIK'], slots: [const WeeklySlot(day: 6, start: '17:00')]),
      item('takim', 'Su Topu', genders: ['KARISIK'], invited: true, slots: [const WeeklySlot(day: 3, start: '21:00')]),
    ];

    Future<PoolsViewModel> loaded() async {
      when(() => repo.items('fac-fethiye')).thenAnswer((_) async => Success(items));
      final vm = PoolsViewModel(repo);
      await vm.load();
      return vm;
    }

    List<String> ids(PoolsViewModel vm) => [...vm.offered, ...vm.invited].map((i) => i.id).toList();

    test('tür seçenekleri dönemdeki programlardan, sayılı; tür süzer', () async {
      final vm = await loaded();
      expect(vm.typeOptions.map((t) => t.key), ['Engelli Saati', 'Su Topu', 'Yüzme Bilen Üye', 'Yüzme Bilmeyen Kurs']);
      expect(vm.typeOptions.every((t) => t.count == 1), isTrue);
      vm.selectType('Su Topu');
      expect(vm.offered, isEmpty);
      expect(vm.invited.map((i) => i.id), ['takim']);
      expect(vm.activeFilterCount, 1);
    });

    test('cinsiyet: programın o türde seansı varsa', () async {
      final vm = await loaded();
      vm.selectGender(PoolGender.female);
      expect(ids(vm), ['uye', 'kurs']);
      vm.selectGender(PoolGender.mixed);
      expect(ids(vm), ['engelli', 'takim']);
    });

    test('kontenjan: boş yer var / dolu', () async {
      final vm = await loaded();
      vm.selectCapacity(PoolCapacity.full);
      expect(ids(vm), ['kurs']);
      vm.selectCapacity(PoolCapacity.available);
      expect(ids(vm), ['uye', 'engelli', 'takim']);
    });

    test('gün ve saat aynı seansta eşleşir; ikisi de çoklu seçim', () async {
      final vm = await loaded();
      vm.toggleWeekPart(WeekPart.weekend);
      expect(ids(vm), ['kurs', 'engelli']);
      vm.toggleDayTime(DayTime.evening);
      expect(ids(vm), ['engelli']);
      vm.toggleWeekPart(WeekPart.weekdays);
      expect(ids(vm), ['uye', 'engelli', 'takim']);
      vm
        ..toggleWeekPart(WeekPart.weekend)
        ..toggleWeekPart(WeekPart.weekdays)
        ..toggleDayTime(DayTime.morning);
      expect(vm.weekParts, isEmpty);
      expect(ids(vm), ['uye', 'kurs', 'engelli', 'takim']);
      vm.toggleDayTime(DayTime.evening);
      expect(ids(vm), ['kurs']);
      expect(vm.activeFilterCount, 1);
    });

    test('ücret sırası; ücretsiz 0 TL', () async {
      final vm = await loaded();
      vm.selectSort(PoolSort.priceDesc);
      expect(vm.offered.map((i) => i.id), ['kurs', 'uye', 'engelli']);
      vm.selectSort(PoolSort.priceAsc);
      expect(vm.offered.map((i) => i.id), ['engelli', 'uye', 'kurs']);
    });

    test('yaş da Filtrele sayısında; Temizle dönem dışındakileri, Filtreleri temizle dönemi de sıfırlar', () async {
      final vm = await loaded();
      vm
        ..selectType('Engelli Saati')
        ..selectGender(PoolGender.male)
        ..toggleDayTime(DayTime.noon)
        ..selectTerm(PoolsViewModel.allTerms)
        ..selectAge((min: null, max: null));
      expect(vm.resultCount, 0);
      expect(vm.activeFilterCount, 4);
      vm.clearFilters();
      expect(vm.activeFilterCount, 0);
      expect(vm.age, isNull);
      expect(vm.termKey, PoolsViewModel.allTerms);
      vm
        ..selectAge((min: null, max: null))
        ..clearAll();
      expect(vm.termKey, PoolsViewModel.openTerms);
      expect(vm.age, isNull);
      expect(vm.resultCount, 4);
    });

    test('başka havuzda seçili tür yoksa 0 sayıyla kalır', () async {
      final vm = await loaded();
      vm.selectType('Su Topu');
      await vm.select('fac-mihrapli');
      expect(vm.type, 'Su Topu');
      expect(vm.typeOptions.firstWhere((t) => t.key == 'Su Topu').count, 0);
      expect(vm.resultCount, 0);
    });
  });
}
