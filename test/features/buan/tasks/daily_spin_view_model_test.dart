import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/daily_spin.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/spin/view_model/daily_spin_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements DailySpinRepository {}

void main() {
  late _Repo repo;
  late DailySpinViewModel vm;
  const slices = [SpinSlice(id: 'a', amount: 10), SpinSlice(id: 'b', amount: 50), SpinSlice(id: 'c', amount: 25)];

  setUp(() {
    repo = _Repo();
    vm = DailySpinViewModel(repo, clock: () => DateTime(2026, 10, 16, 12));
    when(() => repo.status()).thenAnswer((_) async => const Success(DailySpinStatus(available: true, slices: slices)));
  });

  test('yükleme sonrası çevrilebilir', () async {
    await vm.load();
    expect(vm.canSpin, isTrue);
    expect(vm.status!.slices, hasLength(3));
  });

  test('sonuç sunucudan gelir, animasyon bitince kilitlenir', () async {
    final next = DateTime(2026, 10, 17);
    when(() => repo.spin(any())).thenAnswer((_) async => Success(SpinResult(sliceIndex: 1, amount: 50, nextSpinAt: next)));
    await vm.load();
    vm.setMode(SpinMode.shake);
    await vm.spin();

    expect(vm.pendingResult!.sliceIndex, 1);
    expect(vm.spinning, isTrue, reason: 'animasyon sürerken buton pasif');
    expect(vm.mode, SpinMode.wheel, reason: 'salla ile tetiklense de çark gösterilir');
    expect(vm.canSpin, isFalse);

    vm.onSpinAnimationEnd();
    expect(vm.revealed!.amount, 50);
    expect(vm.spinning, isFalse);
    expect(vm.status!.available, isFalse);
    expect(vm.status!.nextSpinAt, next);
    expect(vm.status!.lastAmount, 50);
    verify(() => repo.spin('spin-${DateTime(2026, 10, 16, 12).microsecondsSinceEpoch}')).called(1);

    vm.dismissResult();
    expect(vm.revealed, isNull);
  });

  test('ikinci dokunuş yeni istek atmaz', () async {
    when(() => repo.spin(any())).thenAnswer((_) async => const Success(SpinResult(sliceIndex: 0, amount: 10)));
    await vm.load();
    await Future.wait([vm.spin(), vm.spin()]);
    verify(() => repo.spin(any())).called(1);
  });

  test('sunucu geçersiz dilim dönerse sınırlanır', () async {
    when(() => repo.spin(any())).thenAnswer((_) async => const Success(SpinResult(sliceIndex: 9, amount: 10)));
    await vm.load();
    await vm.spin();
    expect(vm.pendingResult!.sliceIndex, 2);
  });

  test('hata → buton tekrar aktif, hata yayınlanır', () async {
    when(() => repo.spin(any())).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    await vm.spin();
    expect(vm.error, isA<NetworkException>());
    expect(vm.canSpin, isTrue);
    vm.clearError();
    expect(vm.error, isNull);
  });

  test('başarı → liste olayı ateşlenir', () async {
    when(() => repo.spin(any())).thenAnswer((_) async => const Success(SpinResult(sliceIndex: 0, amount: 10)));
    await vm.load();
    final events = BuanTaskEvents.changes.value;
    await vm.spin();
    expect(BuanTaskEvents.changes.value, events + 1);
  });

  test('zaman aşımı sonrası yeniden deneme aynı anahtarla; başarıdan sonra yeni anahtar', () async {
    var t = DateTime(2026, 10, 16, 12);
    vm = DailySpinViewModel(repo, clock: () => t);
    final keys = <String>[];
    var calls = 0;
    when(() => repo.spin(any())).thenAnswer((i) async {
      keys.add(i.positionalArguments.first as String);
      return calls++ == 0 ? const Failure(NetworkException()) : const Success(SpinResult(sliceIndex: 0, amount: 10));
    });
    await vm.load();
    await vm.spin();
    t = t.add(const Duration(seconds: 5));
    await vm.spin();
    expect(keys, hasLength(2));
    expect(keys[1], keys[0], reason: 'sunucu ilk isteği kaydettiyse ikinci kez çevrilmez');

    vm.onSpinAnimationEnd();
    when(() => repo.status()).thenAnswer((_) async => const Success(DailySpinStatus(available: true, slices: slices)));
    await vm.load();
    t = t.add(const Duration(days: 1));
    await vm.spin();
    expect(keys[2], isNot(keys[0]));
  });

  test('kesin ret (422) sonrası anahtar yenilenir', () async {
    var t = DateTime(2026, 10, 16, 12);
    vm = DailySpinViewModel(repo, clock: () => t);
    final keys = <String>[];
    when(() => repo.spin(any())).thenAnswer((i) async {
      keys.add(i.positionalArguments.first as String);
      return const Failure(ValidationException(code: 'buan.puan_kapali'));
    });
    await vm.load();
    await vm.spin();
    t = t.add(const Duration(seconds: 5));
    await vm.spin();
    expect(keys, hasLength(2));
    expect(keys[1], isNot(keys[0]));
  });

  test('sunucu çevirmeyi kaydetmişse (422 dönem hakkı doldu) durum yeniden okunur, buton kapanır', () async {
    when(() => repo.spin(any())).thenAnswer(
      (_) async => const Failure(ValidationException(code: 'buan.donem_hakki_doldu')),
    );
    await vm.load();
    when(() => repo.status()).thenAnswer(
      (_) async => Success(DailySpinStatus(slices: slices, nextSpinAt: DateTime(2026, 10, 17), lastAmount: 50)),
    );
    final states = <Type>[];
    vm.addListener(() => states.add(vm.state.runtimeType));
    await vm.spin();
    expect(vm.error, isA<ValidationException>());
    expect(vm.canSpin, isFalse);
    expect(vm.status!.available, isFalse);
    expect(vm.status!.lastAmount, 50);
    expect(states, everyElement(ViewSuccess<DailySpinStatus>), reason: 'iskelet yok');
    verify(() => repo.status()).called(2);
  });

  test('hata sonrası durum okunamazsa mevcut içerik kalır', () async {
    when(() => repo.spin(any())).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    when(() => repo.status()).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.spin();
    expect(vm.state, isA<ViewSuccess<DailySpinStatus>>());
    expect(vm.canSpin, isTrue);
  });

  test('durum yeniden okunurken buton pasif', () async {
    when(() => repo.spin(any())).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    final status = Completer<ApiResult<DailySpinStatus>>();
    when(() => repo.status()).thenAnswer((_) => status.future);
    final spin = vm.spin();
    await Future<void>.delayed(Duration.zero);
    expect(vm.spinning, isFalse);
    expect(vm.canSpin, isFalse);
    status.complete(const Success(DailySpinStatus(available: true, slices: slices)));
    await spin;
    expect(vm.canSpin, isTrue);
  });

  group('geçmiş sonraki hak anı (cihaz saati sunucudan ileri)', () {
    test('yeniden okuma sınırlı sayıda ve gecikmeyle yapılır, döngü kurulmaz', () async {
      vm = DailySpinViewModel(repo, clock: () => DateTime(2026, 10, 17, 0, 0, 30), staleRetryDelay: const Duration(milliseconds: 5));
      when(() => repo.status()).thenAnswer(
        (_) async => Success(DailySpinStatus(slices: slices, nextSpinAt: DateTime(2026, 10, 17))),
      );
      await vm.load();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      verify(() => repo.status()).called(1 + DailySpinViewModel.maxStaleRetries);
      vm.dispose();
    });

    test('hak açılınca yeniden deneme durur', () async {
      vm = DailySpinViewModel(repo, clock: () => DateTime(2026, 10, 17, 0, 0, 30), staleRetryDelay: const Duration(milliseconds: 5));
      var calls = 0;
      when(() => repo.status()).thenAnswer(
        (_) async => calls++ == 0
            ? Success(DailySpinStatus(slices: slices, nextSpinAt: DateTime(2026, 10, 17)))
            : const Success(DailySpinStatus(available: true, slices: slices)),
      );
      await vm.load();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, 2);
      expect(vm.canSpin, isTrue);
      vm.dispose();
    });

    test('sonraki an ilerideyse yeniden deneme kurulmaz; dispose bekleyen denemeyi iptal eder', () async {
      vm = DailySpinViewModel(repo, clock: () => DateTime(2026, 10, 16, 12), staleRetryDelay: const Duration(milliseconds: 5));
      when(() => repo.status()).thenAnswer(
        (_) async => Success(DailySpinStatus(slices: slices, nextSpinAt: DateTime(2026, 10, 17))),
      );
      await vm.load();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      verify(() => repo.status()).called(1);

      final stale = DailySpinViewModel(repo, clock: () => DateTime(2026, 10, 18), staleRetryDelay: const Duration(milliseconds: 20));
      await stale.load();
      stale.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      verify(() => repo.status()).called(1);
    });
  });

  test('hak yoksa çevrilemez', () async {
    when(() => repo.status()).thenAnswer((_) async => const Success(DailySpinStatus(slices: slices)));
    await vm.load();
    await vm.spin();
    expect(vm.state, isA<ViewSuccess<DailySpinStatus>>());
    verifyNever(() => repo.spin(any()));
  });
}
