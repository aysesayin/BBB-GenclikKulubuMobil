import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/firm/firm.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view_model/firm_entry_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view_model/firm_panel_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'firm_mocks.dart';

void main() {
  late MockFirmRepository repo;

  setUp(() {
    repo = MockFirmRepository();
    when(repo.loadMemberships).thenAnswer((_) async => const Success([firmA, firmB]));
    when(() => repo.panel('f1')).thenAnswer((_) async => const Success(panelA));
    when(() => repo.panel('f2')).thenAnswer((_) async => const Success(FirmPanel(firm: firmB)));
    when(() => repo.usages(any())).thenAnswer((_) async => Success([usage1]));
  });

  test('yetkili değil → boş; panel ve kullanımlar istenmez', () async {
    when(repo.loadMemberships).thenAnswer((_) async => const Success(<FirmSummary>[]));
    final vm = FirmPanelViewModel(repo, autoPoll: false);
    await vm.load();
    expect(vm.state, isA<ViewEmpty<FirmPanel>>());
    verifyNever(() => repo.panel(any()));
  });

  test('ilk firma açılır, kullanımlar yüklenir; davetten gelen firma önceliklidir', () async {
    final vm = FirmPanelViewModel(repo, autoPoll: false);
    await vm.load();
    expect(vm.state.dataOrNull, panelA);
    expect(vm.usages, [usage1]);

    final invited = FirmPanelViewModel(repo, initialFirmId: 'f2', autoPoll: false);
    await invited.load();
    expect(invited.selectedId, 'f2');
    expect(invited.state.dataOrNull?.firm, firmB);
  });

  test('firma değiştirme ve panel hatası', () async {
    final vm = FirmPanelViewModel(repo, autoPoll: false);
    await vm.load();
    await vm.selectFirm('f2');
    expect(vm.state.dataOrNull?.firm.id, 'f2');
    verify(() => repo.usages('f2')).called(1);

    when(() => repo.panel('f1')).thenAnswer((_) async => const Failure(NotFoundException(code: 'firma.bulunamadi')));
    await vm.selectFirm('f1');
    expect(vm.state, isA<ViewError<FirmPanel>>());
  });

  test('kullanım yoklaması hata verirse eski liste kalır', () async {
    final vm = FirmPanelViewModel(repo, autoPoll: false);
    await vm.load();
    when(() => repo.usages('f1')).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.loadUsages();
    expect(vm.usages, [usage1]);
    expect(vm.usagesFailed, isTrue);
  });

  test('ekran görünürken düzenli yoklar, arka planda durur', () async {
    final vm = FirmPanelViewModel(repo, pollEvery: const Duration(milliseconds: 20));
    await vm.load();
    clearInteractions(repo);
    vm.setActive(true);
    await Future<void>.delayed(const Duration(milliseconds: 90));
    expect(verify(() => repo.usages('f1')).callCount, greaterThanOrEqualTo(2));
    vm.setActive(false);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    clearInteractions(repo);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    verifyNever(() => repo.usages(any()));
    vm.dispose();
  });

  test('kullanımlar değişmediyse bildirim gitmez; liste ya da hata durumu değişince gider', () async {
    final vm = FirmPanelViewModel(repo, autoPoll: false);
    await vm.load();
    var notified = 0;
    vm.addListener(() => notified++);
    await vm.loadUsages(); // her yanıt yeni ama eşit liste
    expect(notified, 0);

    when(() => repo.usages('f1')).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.loadUsages();
    await vm.loadUsages();
    expect(notified, 1);

    when(() => repo.usages('f1')).thenAnswer((_) async => Success([usage1]));
    await vm.loadUsages();
    expect(notified, 2);
    expect(vm.usagesFailed, isFalse);

    final usage2 = usage1.copyWith(requestId: 'r2');
    when(() => repo.usages('f1')).thenAnswer((_) async => Success([usage2, usage1]));
    await vm.loadUsages();
    expect(notified, 3);
    expect(vm.usages, [usage2, usage1]);
    vm.dispose();
  });

  test('yeniden etkinleşince (QR ekranından dönüş) beklemeden okur; yükleme bitmeden etkinleşince okumaz', () async {
    final vm = FirmPanelViewModel(repo, pollEvery: const Duration(hours: 1))..setActive(true);
    verifyNever(() => repo.usages(any()));
    await vm.load();
    vm.setActive(false);
    clearInteractions(repo);
    vm.setActive(true);
    await Future<void>.delayed(Duration.zero);
    verify(() => repo.usages('f1')).called(1);
    vm.dispose();
  });

  test('Profil girişi yalnız yetkiliyken görünür ve liste değişince güncellenir', () async {
    when(repo.loadMemberships).thenAnswer((_) async {
      repo.membershipsNotifier.value = const [firmA];
      return const Success([firmA]);
    });
    final vm = FirmEntryViewModel(repo);
    expect(vm.visible, isFalse);
    var notified = 0;
    vm.addListener(() => notified++);
    await vm.load();
    expect(vm.visible, isTrue);
    expect(notified, 1);
    vm.dispose();
  });
}
