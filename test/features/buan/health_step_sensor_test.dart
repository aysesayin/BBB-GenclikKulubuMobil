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
}
