import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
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

  test('misafir: seviye, seri ve puan oturum isterse (401) hata değil, görevlerle açılır', () async {
    final guest = MockBuanRepository();
    when(() => guest.giftMarketEnabled()).thenAnswer((_) async => false);
    when(() => guest.points(page: any(named: 'page'))).thenAnswer((_) async => const Failure(UnauthorizedException()));
    when(() => guest.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => guest.level()).thenAnswer((_) async => const Failure(UnauthorizedException()));
    when(() => guest.streak()).thenAnswer((_) async => const Failure(UnauthorizedException()));
    when(() => guest.tasks()).thenAnswer(
      (_) async => Success([BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.spin)])]),
    );
    final vm = BuanViewModel(guest);
    await vm.load();
    final data = (vm.state as ViewSuccess<BuanHomeData>).data;
    expect(data.level, isNull);
    expect(data.streak, isNull);
    expect(vm.balance, isNull);
    expect(vm.allTasks.map((t) => t.type), [BuanTaskType.spin]);
    vm.dispose();
  });

  test('görev listesi oturum isterse ekran hataya düşer (sayfa "giriş yap" gösterir)', () async {
    when(() => repo.tasks()).thenAnswer((_) async => const Failure(UnauthorizedException()));
    final vm = BuanViewModel(repo);
    await vm.load();
    expect((vm.state as ViewError).error, isA<UnauthorizedException>());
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
    // Bakiye pazar durumuyla aynı turda istenir; pazar kapalıyken okunamaz (503), puanlarim toplamı gösterilir.
    verify(() => live.loadGiftBalance()).called(1);
    vm.dispose();

    when(() => live.giftMarketEnabled()).thenAnswer((_) async => true);
    live.balanceNotifier.value = 900;
    vm = BuanViewModel(live);
    await vm.load();
    expect(vm.balance, 900);
    verify(() => live.loadGiftBalance()).called(1);
    vm.dispose();
  });

  test('canlı: özet (buan/ozetim) hero\'nun tek kaynağı; "Yeniden dene" yalnız puanı okur', () async {
    final live = MockBuanRepository();
    when(() => live.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => live.level()).thenAnswer((_) async => const Success(level));
    when(() => live.streak()).thenAnswer((_) async => Success(streak));
    when(() => live.tasks()).thenAnswer((_) async => const Success(<BuanTaskGroup>[]));
    when(() => live.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage(earned: 1250)));
    when(() => live.giftMarketEnabled()).thenAnswer((_) async => true);
    when(() => live.summary()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = BuanViewModel(live);
    await vm.load();
    // Özet okunamadı: kutu "alınamadı" + "Yeniden dene"; görev listesi yine açılır.
    expect((vm.state is ViewSuccess, vm.summary, vm.summaryFailed), (true, null, true));

    when(() => live.summary()).thenAnswer((_) async {
      live.balanceNotifier.value = 700;
      return const Success(BuanSummary(spendable: 700, reserved: 50, totalEarned: 1300, spent: 600, pendingApproval: 40));
    });
    await vm.retrySummary();
    expect((vm.summary?.spendable, vm.summaryFailed, vm.balance, vm.pendingPoints), (700, false, 700, 40));
    verify(() => live.tasks()).called(1);
    vm.dispose();
  });

  test('cüzdan ucu yokken görev listesi hata verirse hata durumu', () async {
    when(() => repo.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.tasks()).thenAnswer((_) async => const Failure(NetworkException()));
    // Puan bilgisi görevlerle aynı turda istenir.
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
    when(() => repo.points(page: any(named: 'page'))).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = BuanViewModel(repo);
    await vm.load();
    expect(vm.state, isA<ViewError<BuanHomeData>>());
    vm.dispose();
  });

  test('mock: bölümler sunucudaki gibi', () async {
    final vm = BuanViewModel(repo);
    await vm.load();
    final data = (vm.state as ViewSuccess<BuanHomeData>).data;
    expect(data.showSections, isTrue);
    expect(data.earnSections.map((s) => (s.id, s.group?.id)), [('daily', 'daily')]);
    vm.dispose();
  });

  group('canlı: karşılığı olmayan parça çizilmez, "Yakında" yok (11 Ara 2026)', () {
    late ApiBackend backend;

    setUp(() {
      backend = ApiConfig.backend;
      ApiConfig.backend = ApiBackend.live;
    });

    tearDown(() => ApiConfig.backend = backend);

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

    test('cüzdan, seviye, seri yokken: görev sekmeleri çizilir, hero parçaları ve kapalı pazar çizilmez', () async {
      final data = await loadData(liveRepo([BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.steps)])]));
      expect(data.wallet, isNull);
      expect(data.level, isNull);
      expect(data.streak, isNull);
      expect(data.showSections, isTrue);
      expect(data.showMarket, isFalse);
    });

    test('pazar açıkken cüzdan okunamasa da Pazar sekmesi çizilir', () async {
      final live = liveRepo([BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.steps)])]);
      when(() => live.giftMarketEnabled()).thenAnswer((_) async => true);
      expect((await loadData(live)).showMarket, isTrue);
    });

    test('Kazan listesi yalnız sunucu görevleri: bölüm, not ve sıra sunucudaki gibi', () async {
      final steps = task(BuanTaskType.steps, id: 'adim');
      final read = declare('kitap', 'Kütüphanede kitap oku');
      final summer = declare('yaz', 'Yaz okuluna katıl');
      final data = await loadData(
        liveRepo([
          BuanTaskGroup(id: 'daily', title: 'Günlük', note: 'Gece 00:00’da yenilenir', tasks: [steps]),
          BuanTaskGroup(id: 'weekly', title: 'Haftalık', note: 'Pazartesi yenilenir', tasks: [read]),
          BuanTaskGroup(id: 'ozel', title: 'Yaz Okulu', tasks: [summer]),
        ]),
      );
      final sections = data.earnSections;
      expect(sections.map((s) => s.id), ['daily', 'weekly', 'ozel']);
      expect(sections.first.group?.note, 'Gece 00:00’da yenilenir');
      expect(sections.expand((s) => s.tasks), [steps, read, summer]);
    });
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

  group('görev ilerleyince sessiz yenileme (BuanTaskEvents)', () {
    final available = BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.declare, id: 'g')]);
    final done = BuanTaskGroup(id: 'daily', title: 'Günlük', tasks: [task(BuanTaskType.declare, id: 'g', status: BuanTaskStatus.done)]);

    /// Gerçek repository gibi: cüzdan yanıtı paylaşılan bakiyeyi yazar.
    void walletReturns(int balance) => when(() => repo.wallet()).thenAnswer((_) async {
          repo.balanceNotifier.value = balance;
          return Success(BuanWallet(balance: balance));
        });

    test('liste ve hero iskelet göstermeden tazelenir', () async {
      when(() => repo.tasks()).thenAnswer((_) async => Success([available]));
      walletReturns(12450);
      final vm = BuanViewModel(repo);
      await vm.load();
      final states = <ViewState<BuanHomeData>>[];
      vm.addListener(() => states.add(vm.state));

      when(() => repo.tasks()).thenAnswer((_) async => Success([done]));
      walletReturns(12550);
      BuanTaskEvents.changed();
      await pumpEventQueue();

      expect(vm.allTasks.single.isDone, isTrue);
      expect(vm.balance, 12550);
      expect(states, isNot(contains(isA<ViewLoading<BuanHomeData>>())));
      expect(vm.state, isA<ViewSuccess<BuanHomeData>>());
      vm.dispose();
    });

    test('canlı, pazar kapalı: üstteki kazanılan toplam da yeniden okunur', () async {
      final live = MockBuanRepository();
      when(() => live.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => live.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.level()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.tasks()).thenAnswer((_) async => Success([available]));
      when(() => live.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage(earned: 1250)));
      final vm = BuanViewModel(live);
      await vm.load();
      expect(vm.balance, 1250);

      when(() => live.tasks()).thenAnswer((_) async => Success([done]));
      when(() => live.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage(earned: 1350)));
      BuanTaskEvents.changed();
      await pumpEventQueue();

      expect(vm.balance, 1350);
      expect(vm.allTasks.single.isDone, isTrue);
      vm.dispose();
    });

    test('yenileme hata verirse ya da önbellekten gelirse eski veri kalır', () async {
      final vm = BuanViewModel(repo);
      await vm.load();
      final before = vm.state;

      when(() => repo.tasks()).thenAnswer((_) async => const Failure(NetworkException()));
      BuanTaskEvents.changed();
      await pumpEventQueue();
      expect(vm.state, same(before));

      when(() => repo.tasks()).thenAnswer((_) async => Success([done], fromCache: true));
      BuanTaskEvents.changed();
      await pumpEventQueue();
      expect(vm.state, same(before));
      vm.dispose();
    });

    test('yenileme sürerken gelen olaylar tek bir tur daha yükler', () async {
      final vm = BuanViewModel(repo);
      await vm.load();
      clearInteractions(repo);
      BuanTaskEvents.changed();
      BuanTaskEvents.changed();
      BuanTaskEvents.changed();
      await pumpEventQueue();
      verify(() => repo.tasks()).called(2);
      vm.dispose();
    });

    test('kapanan ekran olayı dinlemez', () async {
      final vm = BuanViewModel(repo);
      await vm.load();
      vm.dispose();
      clearInteractions(repo);
      BuanTaskEvents.changed();
      await pumpEventQueue();
      verifyNever(() => repo.tasks());
    });

    test('openTask: görev ekranı olay bildirmediyse dönünce sessizce yeniler', () async {
      when(() => repo.tasks()).thenAnswer((_) async => Success([available]));
      final vm = BuanViewModel(repo);
      await vm.load();
      final states = <ViewState<BuanHomeData>>[];
      vm.addListener(() => states.add(vm.state));
      when(() => repo.tasks()).thenAnswer((_) async => Success([done]));
      clearInteractions(repo);

      await vm.openTask(() async => null);

      verify(() => repo.tasks()).called(1);
      expect(vm.allTasks.single.isDone, isTrue);
      expect(states, isNot(contains(isA<ViewLoading<BuanHomeData>>())));
      vm.dispose();
    });

    test('openTask: görev ekranı olay bildirdiyse dönüşte ikinci kez yüklemez', () async {
      final vm = BuanViewModel(repo);
      await vm.load();
      clearInteractions(repo);

      await vm.openTask(() async {
        BuanTaskEvents.changed();
        await pumpEventQueue();
        return null;
      });
      await pumpEventQueue();

      verify(() => repo.tasks()).called(1);
      vm.dispose();
    });
  });

  group('aşağı çekip yenilerken önceki içerik', () {
    test('görevler ve hero puanı (canlı, pazar kapalı) kaybolmaz', () async {
      final live = MockBuanRepository();
      when(() => live.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => live.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.level()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => live.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage(earned: 1250)));
      when(() => live.tasks()).thenAnswer(
        (_) async => Success([BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [task(BuanTaskType.declare)])]),
      );
      final vm = BuanViewModel(live);
      await vm.load();

      final pending = Completer<ApiResult<List<BuanTaskGroup>>>();
      when(() => live.tasks()).thenAnswer((_) => pending.future);
      final refreshing = vm.refresh();
      expect(vm.state, isA<ViewLoading<BuanHomeData>>());
      expect(vm.allTasks.map((t) => t.type), [BuanTaskType.declare]);
      expect(vm.balance, 1250);

      pending.complete(const Success(<BuanTaskGroup>[]));
      await refreshing;
      expect(vm.allTasks, isEmpty);
      vm.dispose();
    });
  });

  group('routeFor', () {
    test('türüne göre ekran', () {
      expect(BuanViewModel.routeFor(task(BuanTaskType.watch)), '${Routes.watchEarn}?gorev=t');
      // Canlıda izleme görevi otomatik (tamamlama biçimi IZLEME) sayılır ama oynatıcıda açılır.
      expect(
        BuanViewModel.routeFor(task(BuanTaskType.watch, id: 'izle 1').copyWith(automatic: true)),
        '${Routes.watchEarn}?gorev=izle+1',
      );
      expect(BuanViewModel.routeFor(task(BuanTaskType.steps)), Routes.steps);
      // Cevapla ve Çek Kazan dokunulan görevi açar (birden çok yarışma / fotoğraf görevi olabilir).
      expect(BuanViewModel.routeFor(task(BuanTaskType.quiz)), '${Routes.quiz}?gorev=t');
      expect(BuanViewModel.routeFor(task(BuanTaskType.quiz, id: 'bilgi 2')), '${Routes.quiz}?gorev=bilgi+2');
      expect(BuanViewModel.routeFor(task(BuanTaskType.invite)), Routes.invite);
      expect(BuanViewModel.routeFor(task(BuanTaskType.photo)), '${Routes.photoReport}?gorev=t');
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
