import 'dart:async';
import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/steps.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/view_model/step_source.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/view_model/steps_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/widgets/task_dates.dart';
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

/// Bilgilendirme onaylanmış kayıt (ekran doğrudan sensörü açar); onaysız hali `disclosed: false`.
StepTracker _memoryTracker([String? initial, bool disclosed = true]) {
  var store = initial;
  final tracker = StepTracker(read: () => store, write: (v) async => store = v);
  if (disclosed) unawaited(tracker.markDisclosed());
  return tracker;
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

  StepsViewModel make({StepTracker? tracker, Duration timeout = const Duration(seconds: 6), DateTime Function()? clock}) =>
      StepsViewModel(repo, sensor: sensor, tracker: tracker ?? _memoryTracker(), clock: clock ?? () => now, sensorTimeout: timeout);

  group('StepTracker', () {
    // Okumalar arasında dakikalar geçer (aynı anda gelen büyük artış ani sıçramadır, sayılmaz).
    DateTime at(int minutes) => now.add(Duration(minutes: minutes));

    test('aynı gün farkı biriktirir, yeniden başlatmayı tolere eder', () {
      final t = _memoryTracker();
      expect(t.record(1000, now), 0, reason: 'günün ilk okuması taban olur');
      expect(t.record(1500, at(5)), 500);
      expect(t.record(200, at(10)), 700, reason: 'sayaç sıfırlandı → yeni değer eklenir');
      expect(t.today(at(10)), 700);
      expect(t.today(now.add(const Duration(days: 1))), 0);
      expect(t.record(5000, now.add(const Duration(days: 1))), 0, reason: 'yeni gün sıfırdan');
    });

    test('Xiaomi: sayar aylardır sayıyor ve bir kez 0 veriyor; aylık toplam bugüne eklenmez (500 bin görünmüyordu)', () {
      final t = _memoryTracker();
      expect(t.record(500000, now), 0, reason: 'taban');
      expect(t.record(500300, at(5)), 300);
      expect(t.record(0, at(6)), 300, reason: 'dinleme başlarken gelen 0 yeniden başlama sayılmaz');
      expect(t.record(500350, at(7)), 350, reason: '0\'dan değil, önceki gerçek değerden sayılır');
    });

    test('gerçek yeniden başlamada 0\'dan sonraki adımlar yine eklenir', () {
      final t = _memoryTracker();
      t
        ..record(8000, now)
        ..record(8400, at(5)); // 400
      expect(t.record(0, at(6)), 400);
      expect(t.record(25, at(7)), 425, reason: 'açılıştan beri 25 adım');
      expect(t.record(60, at(8)), 460);
    });

    test('günün ilk okuması 0 ise taban olmaz: sonraki gerçek değer taban olur', () {
      final t = _memoryTracker();
      expect(t.record(0, now), 0);
      expect(t.record(480000, at(1)), 0, reason: 'aylık toplam adım sayılmaz');
      expect(t.record(480120, at(2)), 120);
    });

    test('günü tavanın üstüne çıkaran artış eklenmez, yeni değer taban olur', () {
      final t = _memoryTracker();
      t
        ..record(1000, now)
        ..record(1500, at(5)); // 500
      expect(t.record(7, at(6)), 507, reason: 'yeniden başlama');
      expect(t.record(99607, at(480)), 507, reason: '8 saatte 99.600 olabilir ama gün 100 bini aşardı');
      expect(t.record(99707, at(481)), 607);
    });

    test('ani sıçrama sayılmaz: birden 20 bin, 1 dakikada 2 bin, 10 dakikada 30 bin', () {
      final t = _memoryTracker();
      t.record(1000, now);
      expect(t.record(21000, now.add(const Duration(seconds: 30))), 0, reason: '30 saniyede 20 bin olmaz');
      expect(t.record(23000, now.add(const Duration(seconds: 90))), 0, reason: '1 dakikada 2 bin olmaz');
      expect(t.record(53000, at(12)), 0, reason: '10 dakikada 30 bin olmaz');
      expect(t.record(53400, at(14)), 400, reason: 'sonrası yeni tabandan sayılır');
    });

    test('süreye uygun artış sayılır: 1 dakikada 250, 10 dakikada 1.200, saatler sonra 35 bin', () {
      final t = _memoryTracker();
      t.record(1000, now.subtract(const Duration(hours: 3)));
      expect(t.record(1250, now.subtract(const Duration(hours: 3) - const Duration(minutes: 1))), 250);
      expect(t.record(2450, now.subtract(const Duration(hours: 3) - const Duration(minutes: 11))), 1450);
      expect(t.record(37450, now), 36450, reason: '~2 saat 50 dakikada 35 bin: 56 bine kadar olabilir');
    });

    test('eski sürümün kaydında okuma anı yoksa artış gece yarısından beri sayılır', () {
      final t = _memoryTracker(jsonEncode({'day': isoDay(now), 'last': 1000, 'acc': 200}));
      expect(t.record(41000, now), 40200, reason: 'saat 15:00: 15 saatte 40 bin olabilir');
    });

    test('bugün en son okunan toplam saklanır: yalnız artar, gün değişince 0, sayar okuması onu silmez', () async {
      final t = _memoryTracker();
      expect(t.knownToday(now), 0);
      await t.rememberToday(7400, now);
      await t.rememberToday(7000, at(5));
      expect(t.knownToday(at(5)), 7400, reason: 'düşmez');
      await t.rememberToday(500000, at(6));
      expect(t.knownToday(at(6)), 7400, reason: 'tavanı aşan saklanmaz');
      t.record(1000, at(7));
      expect(t.knownToday(at(7)), 7400);
      expect(t.knownToday(now.add(const Duration(days: 1))), 0);
    });

    test('eski sürümün tavanı aşan kaydı: bugün ve dün 0 sayılır, bugün sıfırdan sayılır', () {
      final yesterday = isoDay(now.subtract(const Duration(days: 1)));
      final t = _memoryTracker(
        jsonEncode({'day': isoDay(now), 'last': 500000, 'acc': 499000, 'prevDay': yesterday, 'prevAcc': 498000}),
      );
      expect(t.today(now), 0);
      expect(t.yesterday(now), 0);
      expect(t.record(500100, now), 100);
    });
  });

  test('ekran açılınca bugün en son okunan toplam hemen gösterilir (sunucunun eski değeri değil)', () async {
    when(
      () => repo.report(date: any(named: 'date'), steps: any(named: 'steps')),
    ).thenAnswer((_) async => Success(summary.copyWith(steps: 9100)));
    final tracker = _memoryTracker();
    await tracker.rememberToday(9100, now);
    final vm = StepsViewModel(repo, sensor: _Health()..yesterday = null, tracker: tracker, clock: () => now);
    await vm.start();
    expect(vm.todaySteps, 9100, reason: 'sunucu 6240 diyor; okuma bitmeden 9100 görünür');
    vm.dispose();
  });

  test('günlük toplam veren kaynak tavanı aşan değer verirse gösterilmez, gönderilmez', () async {
    when(
      () => repo.report(date: any(named: 'date'), steps: any(named: 'steps')),
    ).thenAnswer((_) async => Success(summary.copyWith(steps: 7100)));
    final health = _Health()..yesterday = null;
    final vm = StepsViewModel(repo, sensor: health, tracker: _memoryTracker(), clock: () => now);
    await vm.start();
    health.controller.add(500000);
    await Future<void>.delayed(Duration.zero);
    expect(vm.todaySteps, 6240, reason: 'sunucunun değeri kalır');
    health.controller.add(7100);
    await Future<void>.delayed(Duration.zero);
    expect(vm.todaySteps, 7100);
    final sent = verify(() => repo.report(date: any(named: 'date'), steps: captureAny(named: 'steps'))).captured;
    expect(sent, [7100]);
    vm.dispose();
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
    var t = now;
    final vm = make(clock: () => t);
    await vm.start();
    sensor.controller.add(1000);
    await Future<void>.delayed(Duration.zero);
    expect(vm.sensorState, StepSensorState.active);
    t = now.add(const Duration(hours: 1)); // bir saatte 8.300 adım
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

  group('izinlerden önceki bilgilendirme', () {
    test('onaylanmadan sensör (izin soruları) açılmaz, bildirim gitmez; "Devam et" ile açılır', () async {
      when(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps'))).thenAnswer((_) async => Success(summary));
      final health = _Health();
      final tracker = _memoryTracker('{"day":"2026-10-16","last":100,"acc":8000}', false);
      final vm = StepsViewModel(repo, sensor: health, tracker: tracker, clock: () => now);
      await vm.start();
      expect(vm.needsDisclosure, isTrue);
      expect(vm.summary, summary, reason: 'özet yüklenir, ekran boş kalmaz');
      expect(health.controller.hasListener, isFalse);
      expect(tracker.disclosed, isFalse);
      verifyNever(() => repo.report(date: any(named: 'date'), steps: any(named: 'steps')));

      await vm.acceptDisclosure();
      expect(vm.needsDisclosure, isFalse);
      expect(health.controller.hasListener, isTrue);
      expect(tracker.disclosed, isTrue);
      vm.dispose();
    });

    test('onay saklanır: ekran yeniden açılınca ve sayar kaydı güncellenince bir daha sorulmaz', () async {
      final tracker = _memoryTracker(null, false);
      await tracker.markDisclosed();
      tracker
        ..record(1000, now)
        ..record(1500, now.add(const Duration(days: 1)));
      expect(tracker.disclosed, isTrue);
      final vm = make(tracker: tracker);
      await vm.start();
      expect(vm.needsDisclosure, isFalse);
      expect(sensor.controller.hasListener, isTrue);
      vm.dispose();
    });

    test('eski sürümde izin vermiş kişiye de bir kez gösterilir', () async {
      final tracker = _memoryTracker(null, false);
      await tracker.markConsent();
      final vm = make(tracker: tracker);
      await vm.start();
      expect(vm.needsDisclosure, isTrue);
      vm.dispose();
    });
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
