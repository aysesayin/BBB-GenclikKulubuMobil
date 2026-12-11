import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view_model/buan_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  setUp(() {
    repo = MockBuanRepository(balance: 12450);
    when(() => repo.wallet()).thenAnswer((_) async => const Success(wallet));
    when(() => repo.level()).thenAnswer((_) async => const Success(level));
    when(() => repo.streak()).thenAnswer((_) async => Success(streak));
    when(() => repo.tasks()).thenAnswer(
      (_) async => Success([
        BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.steps)]),
        const BuanTaskGroup(id: 'empty', title: 'Boş'),
      ]),
    );
  });

  test('dört kaynağı birleştirir, boş bölümleri atar', () async {
    final vm = BuanViewModel(repo);
    await vm.load();
    final data = (vm.state as ViewSuccess<BuanHomeData>).data;
    expect(data.wallet?.balance, 12450);
    expect(data.level?.name, 'Kâşif');
    expect(data.streak?.days, 7);
    expect(data.groups.map((g) => g.id), ['daily']);
    expect(vm.allTasks.map((t) => t.type), [BuanTaskType.steps]);
    vm.dispose();
  });

  test('herhangi bir kaynak hata verirse hata durumu', () async {
    when(() => repo.streak()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = BuanViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewError<BuanHomeData>>());
    expect((vm.state as ViewError).isOffline, isTrue);
    vm.dispose();
  });

  test('canlı: cüzdan, seviye ve seri ucu yoksa yalnız görevlerle açılır, puan okunamazsa bakiye yok', () async {
    final live = MockBuanRepository();
    when(() => live.giftMarketEnabled()).thenAnswer((_) async => false);
    when(() => live.points(page: any(named: 'page'))).thenAnswer((_) async => const Failure(NetworkException()));
    when(() => live.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.level()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.tasks()).thenAnswer(
      (_) async => Success([BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [task(BuanTaskType.declare)])]),
    );
    final vm = BuanViewModel(live);
    await vm.load();
    final data = (vm.state as ViewSuccess<BuanHomeData>).data;
    expect(data.wallet, isNull);
    expect(data.level, isNull);
    expect(data.streak, isNull);
    expect(vm.balance, isNull);
    expect(vm.allTasks.map((t) => t.type), [BuanTaskType.declare]);
    vm.dispose();
  });

  test('canlı: üstteki puan pazar kapalıyken `puanlarim` kazanılan toplamı, açıkken harcanabilir bakiye', () async {
    final live = MockBuanRepository();
    when(() => live.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.level()).thenAnswer((_) async => const Success(level));
    when(() => live.streak()).thenAnswer((_) async => Success(streak));
    when(() => live.tasks()).thenAnswer((_) async => const Success(<BuanTaskGroup>[]));
    when(() => live.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage(earned: 1250)));
    when(() => live.giftMarketEnabled()).thenAnswer((_) async => false);
    var vm = BuanViewModel(live);
    await vm.load();
    expect(vm.balance, 1250);
    verifyNever(() => live.loadGiftBalance());
    vm.dispose();

    when(() => live.giftMarketEnabled()).thenAnswer((_) async => true);
    live.balanceNotifier.value = 900;
    vm = BuanViewModel(live);
    await vm.load();
    expect(vm.balance, 900);
    verify(() => live.loadGiftBalance()).called(1);
    vm.dispose();
  });

  test('cüzdan ucu yokken görev listesi hata verirse hata durumu', () async {
    when(() => repo.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.tasks()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = BuanViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewError<BuanHomeData>>());
    vm.dispose();
  });

  test('mock: tüm uçlar varken "Yakında" yok; bölümler sunucudaki gibi', () async {
    final vm = BuanViewModel(repo);
    await vm.load();
    final data = (vm.state as ViewSuccess<BuanHomeData>).data;
    expect(data.soon, isFalse);
    expect(data.soonTasks, isEmpty);
    expect(data.showSections, isTrue);
    expect(data.earnSections.map((s) => (s.id, s.group?.id, s.soon.length)), [('daily', 'daily', 0)]);
    vm.dispose();
  });

  group('canlı: tasarımdaki parçalar "Yakında"', () {
    late ApiBackend backend;
    late bool showSoon;

    setUp(() {
      backend = ApiConfig.backend;
      showSoon = ApiConfig.showComingSoon;
      ApiConfig.backend = ApiBackend.live;
      ApiConfig.showComingSoon = true;
    });

    tearDown(() {
      ApiConfig.backend = backend;
      ApiConfig.showComingSoon = showSoon;
    });

    MockBuanRepository liveRepo(List<BuanTaskGroup> groups) {
      final live = MockBuanRepository();
      when(() => live.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => live.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage()));
      when(() => live.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.level()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.tasks()).thenAnswer((_) async => Success(groups));
      return live;
    }

    BuanTask declare(String id, String title) => BuanTask(id: id, type: BuanTaskType.declare, title: title, points: 20);

    Future<BuanHomeData> loadData(MockBuanRepository live) async {
      final vm = BuanViewModel(live);
      await vm.load();
      final data = (vm.state as ViewSuccess<BuanHomeData>).data;
      vm.dispose();
      return data;
    }

    test('cüzdan, seviye, seri yokken sekmeler ve hero yer tutucuları "Yakında"', () async {
      final data = await loadData(liveRepo([BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.steps)])]));
      expect(data.wallet, isNull);
      expect(data.soon, isTrue);
      expect(data.showSections, isTrue);
    });

    test('İzle / Cevapla / Fikir / Çek tasarımdaki bölümlerinde, sunucu görevlerinden sonra; boş bölüm yalnız "Yakında"', () async {
      final steps = task(BuanTaskType.steps, id: 'adim');
      final read = declare('kitap', 'Kütüphanede kitap oku');
      final data = await loadData(
        liveRepo([
          BuanTaskGroup(id: 'daily', title: 'Günlük', note: 'Gece 00:00’da yenilenir', tasks: [steps]),
          BuanTaskGroup(id: 'weekly', title: 'Haftalık', note: 'Pazartesi yenilenir', tasks: [read]),
        ]),
      );
      expect(data.soonTasks, BuanSoonTask.values);
      final sections = data.earnSections;
      expect(sections.map((s) => s.id), ['daily', 'weekly', 'campaign']);
      expect(sections[0].tasks, [steps]);
      expect(sections[0].soon, [BuanSoonTask.watch]);
      expect(sections[0].group?.note, 'Gece 00:00’da yenilenir');
      expect(sections[1].tasks, [read]);
      expect(sections[1].soon, [BuanSoonTask.quiz, BuanSoonTask.idea]);
      // Sunucuda kampanya bölümü yok: yalnız Çek Kazan, notsuz.
      expect(sections[2].group, isNull);
      expect(sections[2].tasks, isEmpty);
      expect(sections[2].soon, [BuanSoonTask.photo]);
      // Sunucu görevleri değişmeden kalır.
      expect(data.groups.expand((g) => g.tasks), [steps, read]);
    });

    test('sunucuda aynı türden ya da aynı adlı (beyan) görev varsa "Yakında" kartı yok', () async {
      final data = await loadData(
        liveRepo([
          BuanTaskGroup(
            id: 'daily',
            title: 'Günlük',
            tasks: [task(BuanTaskType.watch, id: 'izle'), declare('cevap', 'Cevapla Kazan')],
          ),
          BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [declare('fikir', 'Fikrini paylaş')]),
          BuanTaskGroup(id: 'campaign', title: 'Özel Kampanyalar', tasks: [declare('foto', 'Fotoğraf çek, kazan')]),
        ]),
      );
      expect(data.soonTasks, isEmpty);
      expect(data.earnSections.map((s) => s.id), ['daily', 'weekly', 'campaign']);
      expect(data.earnSections.every((s) => s.soon.isEmpty), isTrue);
    });

    test('oyun puanı görevi (oyun-*) Cevapla Kazan yerine sayılmaz', () async {
      final data = await loadData(
        liveRepo([
          BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [declare('oyun-bursa-bilgi', 'Bursa Bilgi Yarışması')]),
        ]),
      );
      expect(data.soonTasks, contains(BuanSoonTask.quiz));
    });

    test('tasarımda olmayan sunucu bölümü sonda kalır', () async {
      final data = await loadData(
        liveRepo([
          BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [task(BuanTaskType.declare, id: 'h')]),
          BuanTaskGroup(id: 'ozel', title: 'Yaz Okulu', tasks: [task(BuanTaskType.declare, id: 'y')]),
        ]),
      );
      expect(data.earnSections.map((s) => s.id), ['daily', 'weekly', 'campaign', 'ozel']);
    });

    test('YAKINDA=false: yer tutucu yok (sekme, hero, görev kartı); yalnız sunucu görevleri', () async {
      ApiConfig.showComingSoon = false;
      final data = await loadData(liveRepo([BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.steps)])]));
      expect(data.soon, isFalse);
      expect(data.showSections, isFalse);
      expect(data.soonTasks, isEmpty);
      expect(data.earnSections.map((s) => s.id), ['daily']);
    });
  });

  test('mock: tasarım görevi eksik olsa da "Yakında" kartı eklenmez', () async {
    final vm = BuanViewModel(repo);
    await vm.load();
    expect((vm.state as ViewSuccess<BuanHomeData>).data.soonTasks, isEmpty);
    vm.dispose();
  });

  test('paylaşılan bakiye değişince dinleyicileri uyarır', () async {
    final vm = BuanViewModel(repo);
    await vm.load();
    var notified = 0;
    vm.addListener(() => notified++);
    repo.balanceNotifier.value = 4450;
    expect(notified, 1);
    expect(vm.balance, 4450);
    vm.dispose();
  });

  group('routeFor', () {
    test('türüne göre ekran', () {
      expect(BuanViewModel.routeFor(task(BuanTaskType.watch)), Routes.watchEarn);
      expect(BuanViewModel.routeFor(task(BuanTaskType.steps)), Routes.steps);
      expect(BuanViewModel.routeFor(task(BuanTaskType.quiz)), Routes.quiz);
      expect(BuanViewModel.routeFor(task(BuanTaskType.invite)), Routes.invite);
      expect(BuanViewModel.routeFor(task(BuanTaskType.photo)), Routes.photoReport);
      expect(BuanViewModel.routeFor(task(BuanTaskType.spin)), Routes.dailySpin);
      expect(BuanViewModel.routeFor(task(BuanTaskType.qr)), Routes.qrScan);
    });

    test('akışı olmayan türler genel görev detayına gider', () {
      for (final t in [
        BuanTaskType.follow,
        BuanTaskType.volunteer,
        BuanTaskType.biko,
        BuanTaskType.idea,
        BuanTaskType.declare,
        BuanTaskType.survey,
        BuanTaskType.attend,
        BuanTaskType.appLogin,
        BuanTaskType.unknown,
      ]) {
        expect(BuanViewModel.routeFor(task(t, id: 'tsk-x')), Routes.task('tsk-x'), reason: t.name);
      }
    });

    test('kilitli ve tamamlanmış görev kendi akışına değil detaya gider', () {
      expect(BuanViewModel.routeFor(task(BuanTaskType.watch, status: BuanTaskStatus.locked, id: 'w')), Routes.task('w'));
      expect(BuanViewModel.routeFor(task(BuanTaskType.watch, status: BuanTaskStatus.done, id: 'w')), Routes.task('w'));
      expect(BuanViewModel.routeFor(task(BuanTaskType.invite, status: BuanTaskStatus.pending)), Routes.invite);
    });

    test('canlıda olayla tamamlanan görev (adım, davet, merkeze geliş) kendi akışına değil detaya gider', () {
      expect(BuanViewModel.routeFor(task(BuanTaskType.steps, id: 'oto').copyWith(automatic: true)), Routes.steps);
      for (final t in [BuanTaskType.invite, BuanTaskType.qr]) {
        final auto = task(t, id: 'oto').copyWith(automatic: true);
        expect(BuanViewModel.routeFor(auto), Routes.task('oto'), reason: t.name);
      }
    });
  });
}
