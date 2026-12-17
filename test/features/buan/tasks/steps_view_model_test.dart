import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/steps.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/view_model/step_source.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/view_model/steps_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements StepsRepository {}

class _Sensor implements StepSensor {
  final controller = StreamController<int>.broadcast();
  @override
  Stream<int> stepsSinceBoot() => controller.stream;
}

class _Health extends _Sensor implements DailyTotalSensor {
  int? yesterday = 12000;
  int? today;
  List<StepDay> previous = const [];
  int previousCalls = 0;
  @override
  Future<int?> yesterdayTotal() async => yesterday;
  @override
  Future<int?> todayTotal() async => today;
  @override
  Future<List<StepDay>> previousDays(int count) async {
    previousCalls++;
    return previous;
  }
}

StepTracker _memoryTracker([String? initial]) {
  var store = initial;
  return StepTracker(read: () => store, write: (v) async => store = v);
}

void main() {
  final now = DateTime(2026, 10, 16, 15);
  final summary = StepsSummary(
    date: DateTime(2026, 10, 16),
    goal: 8000,
    reward: 750,
    steps: 6240,
    week: [
      StepDay(date: DateTime(2026, 10, 15), steps: 9000),
      StepDay(date: DateTime(2026, 10, 14), steps: 3000),
    ],
  );
  late _Repo repo;
  late _Sensor sensor;

  setUp(() {
    repo = _Repo();
    sensor = _Sensor();
    when(() => repo.summary()).thenAnswer((_) async => Success(summary));
  });

  StepsViewModel make({StepTracker? tracker, Duration timeout = const Duration(seconds: 6)}) =>
      StepsViewModel(repo, sensor: sensor, tracker: tracker ?? _memoryTracker(), clock: () => now, sensorTimeout: timeout);

  group('StepTracker', () {
    test('aynı gün farkı biriktirir, yeniden başlatmayı tolere eder', () {
      final t = _memoryTracker();
      expect(t.record(1000, now), 0, reason: 'günün ilk okuması taban olur');
      expect(t.record(1500, now), 500);
      expect(t.record(200, now), 700, reason: 'sayaç sıfırlandı → yeni değer eklenir');
      expect(t.today(now), 700);
      expect(t.today(now.add(const Duration(days: 1))), 0);
      expect(t.record(5000, now.add(const Duration(days: 1))), 0, reason: 'yeni gün sıfırdan');
    });
  });

  test('sunucu değeri gösterilir, hedefe kalan hesaplanır', () async {
    final vm = make();
    await vm.start();
    expect(vm.todaySteps, 6240);
    expect(vm.reached, isFalse);
    expect(vm.remaining, 1760);
    expect(vm.goalDays, 1);
    expect(vm.distanceKm, closeTo(4.68, .01));
    vm.dispose();
  });

  test('sensör adımı sunucuyu geçince ödül alınır', () async {
    when(
      () => repo.report(
        date: any(named: 'date'),
        steps: any(named: 'steps'),
      ),
    ).thenAnswer((_) async => Success(summary.copyWith(steps: 8100, claimed: true, awarded: 750)));
    final vm = make(tracker: _memoryTracker('{"day":"2026-10-16","last":100,"acc":8000}'));
    await vm.start();
    // Kayıtlı 8000 cihaz adımı > sunucu 6240 → açılışta eşitlenir.
    verify(() => repo.report(date: '2026-10-16', steps: 8000)).called(1);
    expect(vm.claimed, isTrue);
    expect(vm.takeAward(), 750);
    expect(vm.takeAward(), 0, reason: 'ödül bir kez gösterilir');
    expect(vm.syncedAt, now);
    vm.dispose();
  });

  test('sensör olayı state günceller; hedefte claim gönderir', () async {
    when(
      () => repo.report(
        date: any(named: 'date'),
        steps: any(named: 'steps'),
      ),
    ).thenAnswer((_) async => Success(summary.copyWith(steps: 8300, claimed: true, awarded: 750)));
    final vm = make();
    await vm.start();
    sensor.controller.add(1000);
    await Future<void>.delayed(Duration.zero);
    expect(vm.sensorState, StepSensorState.active);
    sensor.controller.add(9300);
    await Future<void>.delayed(Duration.zero);
    expect(vm.todaySteps, 8300);
    expect(vm.reached, isTrue);
    await vm.claim();
    verify(() => repo.report(date: '2026-10-16', steps: 8300)).called(1);
    expect(vm.claimed, isTrue);
    await vm.claim();
    verifyNever(
      () => repo.report(
        date: any(named: 'date'),
        steps: any(named: 'steps'),
      ),
    );
    vm.dispose();
  });

  test('izin reddi → denied; yanıt yoksa → unavailable', () async {
    final vm = make(timeout: const Duration(milliseconds: 10));
    await vm.start();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(vm.sensorState, StepSensorState.unavailable);

    vm.retrySensor();
    expect(vm.sensorState, StepSensorState.starting);
    sensor.controller.addError(const StepSensorException(denied: true));
    await Future<void>.delayed(Duration.zero);
    expect(vm.sensorState, StepSensorState.denied);
    vm.dispose();
  });

  test('mobil BU\'AN kapalı (Unavailable) → "Yakında"; sensör (Sağlık izni) açılmaz, bildirim gitmez', () async {
    when(() => repo.summary()).thenAnswer((_) async => const Failure(UnavailableException()));
    final vm = make();
    await vm.start();
    expect(vm.soon, isTrue);
    expect(sensor.controller.hasListener, isFalse);
    verifyNever(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')));
    vm.dispose();
  });

  test('başka hata "Yakında" değildir; sensör yine açılır', () async {
    when(() => repo.summary()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.start();
    expect(vm.soon, isFalse);
    expect(sensor.controller.hasListener, isTrue);
    vm.dispose();
  });

  test('yeniden yüklenirken eski özet: halka boşalmaz, kalan adım 0 olmaz', () async {
    final vm = make();
    await vm.start();
    final pending = Completer<ApiResult<StepsSummary>>();
    when(() => repo.summary()).thenAnswer((_) => pending.future);
    final reload = vm.load();
    expect(vm.state.isLoading, isTrue);
    expect((vm.goal, vm.remaining, vm.reached), (8000, 1760, false));
    expect(vm.progress, closeTo(6240 / 8000, .001));
    pending.complete(Success(summary));
    await reload;
    vm.dispose();
  });

  test('bildirim işlendi ama özet okunamadı (hedef 0): hedef ve ödül korunur, adım ve ödül alınır', () async {
    var events = 0;
    void onEvent() => events++;
    BuanTaskEvents.changes.addListener(onEvent);
    addTearDown(() => BuanTaskEvents.changes.removeListener(onEvent));
    when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
        .thenAnswer((_) async => Success(StepsSummary(date: DateTime(2026, 10, 16), goal: 0, reward: 0, steps: 8100, awarded: 50)));
    final vm = make(tracker: _memoryTracker('{"day":"2026-10-16","last":100,"acc":8100}'));
    await vm.start();
    expect((vm.goal, vm.summary?.reward, vm.todaySteps, vm.reached), (8000, 750, 8100, true));
    expect(vm.takeAward(), 50);
    expect(events, 1, reason: 'ödül verildi → BU\'AN listesi yenilenir');
    vm.dispose();
  });

  test('değişiklik yoksa BU\'AN listesine olay gitmez', () async {
    var events = 0;
    void onEvent() => events++;
    BuanTaskEvents.changes.addListener(onEvent);
    addTearDown(() => BuanTaskEvents.changes.removeListener(onEvent));
    when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
        .thenAnswer((_) async => Success(summary.copyWith(steps: 7000)));
    final vm = make(tracker: _memoryTracker('{"day":"2026-10-16","last":100,"acc":7000}'));
    await vm.start();
    expect(vm.todaySteps, 7000);
    expect(events, 0);
    vm.dispose();
  });

  test('bildirim hatası yayınlanır', () async {
    when(
      () => repo.report(
        date: any(named: 'date'),
        steps: any(named: 'steps'),
      ),
    ).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.start();
    await vm.sync();
    expect(vm.error, isA<NetworkException>());
    expect(vm.syncing, isFalse);
    vm.dispose();
  });

  group('oturum uygulamadan açılmamış (403 buan.mobil_kanal_gerekli)', () {
    const channel = Failure<StepsSummary>(ForbiddenException(code: StepsViewModel.mobileChannelRequired));

    test('hata yayınlanmaz, not kalır; kendiliğinden gönderim durur, düğme yine dener', () async {
      final health = _Health()..yesterday = null;
      var probes = 0;
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps'))).thenAnswer((_) async => channel);
      final vm = StepsViewModel(
        repo,
        sensor: health,
        tracker: _memoryTracker(),
        clock: () => now,
        mobileLoginOpen: () async {
          probes++;
          return false;
        },
      );
      await vm.start();
      health.controller.add(7000);
      await pumpEventQueue();
      verify(() => repo.report(date: '2026-10-16', steps: 7000)).called(1);
      expect(vm.channelBlocked, isTrue);
      expect(vm.error, isNull, reason: 'snackbar yok, sayfada not');
      expect(vm.reloginHelps, isFalse, reason: 'uygulamadan giriş kapalı: "Giriş yap" döngüye sokar');

      health.controller.add(7500);
      await pumpEventQueue();
      verifyNever(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')));
      expect(vm.todaySteps, 7500, reason: 'adım sayılmaya devam eder');

      await vm.updateSteps();
      verify(() => repo.report(date: '2026-10-16', steps: 7500)).called(1);
      expect(probes, 1, reason: 'giriş durumu ekran başına bir kez sorulur');
      vm.dispose();
    });

    test('uygulamadan giriş açıksa yeniden giriş önerilir', () async {
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps'))).thenAnswer((_) async => channel);
      final vm = StepsViewModel(repo, sensor: sensor, tracker: _memoryTracker(), clock: () => now, mobileLoginOpen: () async => true);
      await vm.start();
      await vm.sync();
      expect(vm.channelBlocked, isTrue);
      expect(vm.reloginHelps, isTrue);
      vm.dispose();
    });
  });

  group('günlük toplam veren kaynak (Apple Sağlık / Health Connect)', () {
    test('değer doğrudan günün toplamı; yükselince kendiliğinden bildirilir, değişmeyen değer yeniden gönderilmez', () async {
      final health = _Health()..yesterday = null;
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
          .thenAnswer((inv) async => Success(summary.copyWith(steps: inv.namedArguments[#steps] as int, awarded: 50)));
      final vm = StepsViewModel(repo, sensor: health, tracker: _memoryTracker(), clock: () => now);
      await vm.start();
      health.controller.add(9000);
      await pumpEventQueue();
      expect(vm.todaySteps, 9000);
      verify(() => repo.report(date: '2026-10-16', steps: 9000)).called(1);
      expect(vm.takeAward(), 50);
      health.controller.add(9000);
      await pumpEventQueue();
      verifyNever(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')));
      vm.dispose();
    });

    test('sunucu geçmiş vermiyorsa haftalık günler sağlık kaynağından okunur (bir kez)', () async {
      final health = _Health()
        ..yesterday = null
        ..previous = [StepDay(date: DateTime(2026, 10, 15), steps: 9000), StepDay(date: DateTime(2026, 10, 14), steps: 3000)];
      when(() => repo.summary()).thenAnswer((_) async => Success(summary.copyWith(week: const [])));
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
          .thenAnswer((inv) async => Success(summary.copyWith(week: const [], steps: inv.namedArguments[#steps] as int)));
      final vm = StepsViewModel(repo, sensor: health, tracker: _memoryTracker(), clock: () => now);
      await vm.start();
      expect(vm.week, isEmpty, reason: 'izin/okuma olmadan geçmiş yok');
      health.controller.add(6500);
      await pumpEventQueue();
      expect(vm.week.map((d) => d.steps), [9000, 3000]);
      expect(vm.goalDays, 1);
      expect(vm.readAt, now);
      health.controller.add(6600);
      await pumpEventQueue();
      expect(health.previousCalls, 1, reason: 'gün içinde yeniden okunmaz');
      vm.dispose();
    });

    test('"Adımlarımı güncelle" kaynağı hemen okuyup bildirir', () async {
      final health = _Health()
        ..yesterday = null
        ..today = 7100;
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
          .thenAnswer((inv) async => Success(summary.copyWith(steps: inv.namedArguments[#steps] as int)));
      final vm = StepsViewModel(repo, sensor: health, tracker: _memoryTracker(), clock: () => now);
      await vm.start();
      health.controller.add(6300);
      await pumpEventQueue();
      clearInteractions(repo);
      await vm.updateSteps();
      verify(() => repo.report(date: '2026-10-16', steps: 7100)).called(1);
      expect(vm.todaySteps, 7100);
      vm.dispose();
    });

    test('dünün son toplamı günde bir kez bildirilir', () async {
      final health = _Health();
      final tracker = _memoryTracker();
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
          .thenAnswer((_) async => Success(summary));
      final vm = StepsViewModel(repo, sensor: health, tracker: tracker, clock: () => now);
      await vm.start();
      verify(() => repo.report(date: '2026-10-15', steps: 12000)).called(1);
      vm.dispose();
      final again = StepsViewModel(repo, sensor: health, tracker: tracker, clock: () => now);
      await again.start();
      verifyNever(() => repo.report(date: '2026-10-15', steps: any(named: 'steps')));
      again.dispose();
    });
  });

  group('gece yarısı geçince', () {
    final tomorrow = StepsSummary(date: DateTime(2026, 10, 17), goal: 8000, reward: 750, steps: 0, week: const []);

    test('günlük toplam kaynağında yeni günün değeri dünün özetine takılmadan bildirilir', () async {
      var clock = DateTime(2026, 10, 16, 23, 50);
      final health = _Health()..yesterday = null;
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
          .thenAnswer((inv) async => Success(tomorrow.copyWith(steps: inv.namedArguments[#steps] as int)));
      final vm = StepsViewModel(repo, sensor: health, tracker: _memoryTracker(), clock: () => clock);
      await vm.start();
      expect(vm.todaySteps, 6240);

      clock = DateTime(2026, 10, 17, 0, 10);
      when(() => repo.summary()).thenAnswer((_) async => Success(tomorrow));
      health.controller.add(300);
      await pumpEventQueue();
      verify(() => repo.report(date: '2026-10-17', steps: 300)).called(1);
      expect(vm.todaySteps, 300, reason: 'dünün 6240 adımı bugüne taşınmaz');
      vm.dispose();
    });

    test('00:10 eşitlemesi dünün sayısını bugünün tarihiyle göndermez', () async {
      var clock = DateTime(2026, 10, 16, 23, 50);
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')))
          .thenAnswer((inv) async => Success(tomorrow.copyWith(steps: inv.namedArguments[#steps] as int)));
      final vm = StepsViewModel(
        repo,
        sensor: sensor,
        tracker: _memoryTracker('{"day":"2026-10-16","last":100,"acc":5000}'),
        clock: () => clock,
      );
      await vm.start();
      verifyNever(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')));

      clock = DateTime(2026, 10, 17, 0, 10);
      when(() => repo.summary()).thenAnswer((_) async => Success(tomorrow));
      await vm.sync();
      verify(() => repo.report(date: '2026-10-17', steps: 0)).called(1);
      verifyNever(() => repo.report(date: '2026-10-17', steps: 6240));
      expect(vm.todaySteps, 0);
      vm.dispose();
    });
  });
}
