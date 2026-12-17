import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/view_model/step_source.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mocktail/mocktail.dart';

class _MockHealth extends Mock implements Health {}

void main() {
  late _MockHealth health;

  setUpAll(() => registerFallbackValue(DateTime(2026)));

  setUp(() {
    health = _MockHealth();
    when(() => health.configure()).thenAnswer((_) async {});
    when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => true);
    when(() => health.requestAuthorization(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => true);
    when(
      () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
    ).thenAnswer((_) async => 4200);
  });

  test('elle girilen adımlar sayılmaz: bugünün ve dünün toplamı manuel kayıtlar dışarıda okunur', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS; // Android'deki izin isteği eklenti ister
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final sensor = HealthStepSensor(health: health);
    expect(await sensor.stepsSinceBoot().first, 4200);
    expect(await sensor.yesterdayTotal(), 4200);
    verify(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: false)).called(2);
    verifyNever(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: true));
  });

  test('önceki günler takvim günüyle, eskiden yeniye okunur; kaydı olmayan gün 0 (gün atlanmaz)', () async {
    final starts = <DateTime>[];
    when(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry'))).thenAnswer((inv) async {
      final from = inv.positionalArguments[0] as DateTime;
      starts.add(from);
      return starts.length == 2 ? null : 1000 * starts.length;
    });
    final days = await HealthStepSensor(health: health).previousDays(3);
    final now = DateTime.now();
    expect(starts, [for (var i = 3; i >= 1; i--) DateTime(now.year, now.month, now.day - i)]);
    expect(days.map((d) => (d.date, d.steps)), [(starts[0], 1000), (starts[1], 0), (starts[2], 3000)]);
  });

  test('bir gün okunamazsa hafta hiç verilmez (grafik gün atlamaz, payda küçülmez)', () async {
    var calls = 0;
    when(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry'))).thenAnswer((_) async {
      if (++calls == 2) throw StateError('okunamadı');
      return 5000;
    });
    expect(await HealthStepSensor(health: health).previousDays(3), isEmpty);
  });
}
