import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/athlete_dues.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/training_branch.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/training_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/training/branches/view/training_branch_view.dart';
import 'package:bbb_genclik_kulubu_app/features/training/branches/view_model/training_branches_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/training/branches/widgets/training_branches_section.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view/dues_view.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view_model/dues_entry_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view_model/dues_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import '../events/discover_test_app.dart';
import 'training_fakes.dart';

void main() {
  late FakeTrainingRepository repo;

  setUpAll(() async => initializeDateFormatting('tr'));

  setUp(() {
    LoadableViewModel.clearMemo();
    repo = FakeTrainingRepository.sample();
    sl.registerSingleton<TrainingRepository>(repo);
  });
  tearDown(sl.reset);

  group('Aidatlarım satırı (Profil)', () {
    test('sporcu kaydı olana görünür, borç varsa etiketlenir', () async {
      final vm = DuesEntryViewModel(repo);
      await vm.load();
      expect(vm.visible, isTrue);
      expect(vm.hasDebt, isTrue);
    });

    test('sporcu yoksa ya da uç hata verirse satır yok', () async {
      repo.athletes = const Success([]);
      final none = DuesEntryViewModel(repo);
      await none.load();
      expect(none.visible, isFalse);
      repo.athletes = const Failure(NetworkException());
      final failed = DuesEntryViewModel(repo);
      await failed.load();
      expect(failed.visible, isFalse);
    });
  });

  group('DuesViewModel', () {
    test('ödeme geçmişi okunamazsa aidatlar yine görünür, geçmiş bölümü çizilmez', () async {
      repo.payments = const Failure(NetworkException());
      final vm = DuesViewModel(repo);
      await vm.load();
      final data = vm.state.dataOrNull!;
      expect(data.athletes, hasLength(1));
      expect(data.payments, isNull);
    });

    test('sporcu da geçmiş de yoksa boş durum; aidatlar okunamazsa hata', () async {
      repo
        ..athletes = const Success([])
        ..payments = const Success([]);
      final empty = DuesViewModel(repo);
      await empty.load();
      expect(empty.state, isA<ViewEmpty<DuesOverview>>());
      repo.athletes = const Failure(NetworkException());
      final failed = DuesViewModel(repo);
      await failed.load();
      expect(failed.state, isA<ViewError<DuesOverview>>());
    });
  });

  Widget section() => Scaffold(
        body: ChangeNotifierProvider(
          create: (_) => TrainingBranchesViewModel(repo)..load(),
          child: const SingleChildScrollView(child: TrainingBranchesSection()),
        ),
      );

  testWidgets('Spor Okulları bölümü: branşlar; branş yoksa ya da liste okunamazsa hiç çizilmez', (tester) async {
    await pumpDiscoverScreen(tester, section());
    expect(find.text('Antrenman branşları'), findsOneWidget);
    expect(find.text('Yüzme'), findsOneWidget);
    expect(find.text('3 grup · Aylık 600 ₺'), findsOneWidget);
    for (final r in <ApiResult<List<TrainingBranch>>>[const Success([]), const Failure(NetworkException())]) {
      repo.branchList = r;
      await tester.pumpWidget(const SizedBox());
      await pumpDiscoverScreen(tester, section());
      expect(find.text('Antrenman branşları'), findsNothing);
    }
  });

  for (final (name, size, dark, easy) in [
    ('393', const Size(393, 1700), false, false),
    ('360 koyu', const Size(360, 1700), true, false),
    ('360 kolay', const Size(360, 1900), false, true),
  ]) {
    testWidgets('Branş sayfası @$name: aidat, tanıtım, eğitmen notu, gruplar ve şartları', (tester) async {
      await pumpDiscoverScreen(tester, const TrainingBranchView(slug: 'yuzme'), size: size, dark: dark, easyMode: easy);
      expect(find.text('Aylık aidat: 600 ₺'), findsOneWidget);
      expect(find.text('Kayıt eğitmen tarafından yapılır'), findsOneWidget);
      expect(find.textContaining('Yeni sporcular'), findsOneWidget);
      expect(find.text('7–10 yaş'), findsOneWidget);
      expect(find.text('2012 ve sonrası doğumlu · Yalnız kadınlar · 50 metre serbest yüzebilmek'), findsOneWidget);
      expect(find.text('Katılım şartı yok'), findsOneWidget);
      expect(find.text('Pazartesi, Çarşamba ve Cuma · 17:00–19:30'), findsOneWidget);
      expect(find.text('30 kişilik'), findsOneWidget);
      expect(find.text('0 kişilik'), findsNothing);
      // Tanıtım temizlenmiş HTML: etiketler görünmez, kalın parça metin içinde.
      expect(find.textContaining('<p>'), findsNothing);
      expect(find.textContaining('seviyesine uygun gruba'), findsOneWidget);
      // Kalan yer / Dolu ve sezon (site branş sayfası); kontenjansız grupta yer satırı yok.
      expect(find.text('3 yer kaldı'), findsOneWidget);
      expect(find.text('Dolu'), findsOneWidget);
      expect(find.byKey(const Key('trainingGroupPlaces')), findsNWidgets(2));
      expect(find.text('2026–2027 sezonu · 1 Eylül 2026 – 30 Haziran 2027'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Aidatlarım @$name: borç, ödenmemiş aylar, tüm aylar, geçmiş', (tester) async {
      await pumpDiscoverScreen(tester, const DuesView(), size: size, dark: dark, easyMode: easy);
      expect(find.text('Ela S. E.'), findsOneWidget);
      expect(find.text('1.200,00 ₺'), findsOneWidget);
      expect(find.text('1 ay gecikti'), findsOneWidget);
      expect(find.text('Kasım 2026'), findsOneWidget);
      expect(find.text('600 ₺ · Son ödeme 10 Kasım'), findsOneWidget);
      expect(find.text('Muaf'), findsNothing); // önce yalnız ödenmemiş aylar
      await tester.tap(find.text('Tüm ayları göster (4)'));
      await tester.pump();
      expect(find.text('Muaf'), findsOneWidget);
      expect(find.text('Ödeme geçmişi'), findsOneWidget);
      expect(find.textContaining('4 Eylül 2026'), findsOneWidget);
      expect(find.textContaining('ödemesi şu an kapalı'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Yazı iki katıyken branş ve aidat sayfaları taşmaz', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpDiscoverScreen(tester, const TrainingBranchView(slug: 'yuzme'), size: const Size(360, 2600));
    expect(tester.takeException(), isNull);
    await pumpDiscoverScreen(tester, const DuesView(), size: const Size(360, 2600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Online ödeme kapalıysa borç görünür ve kapalı olduğu yazar; borç yoksa "Ödenmemiş ay yok"', (tester) async {
    repo.athletes = const Success([
      AthleteDues(id: '1', name: 'Can', branch: 'Judo', debt: 450, months: [DuesMonth(key: '2026-12-01', amount: 450, status: DuesMonthStatus.unpaid)]),
      AthleteDues(id: '2', name: 'Ela', branch: 'Yüzme', active: false),
    ]);
    await pumpDiscoverScreen(tester, const DuesView());
    expect(find.textContaining('Online aidat ödemesi şu an kapalı'), findsOneWidget);
    expect(find.text('Ödenmemiş ay yok'), findsOneWidget);
    expect(find.text('Pasif kayıt'), findsOneWidget);
  });
}
