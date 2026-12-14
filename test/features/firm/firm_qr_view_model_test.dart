import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/firm/firm.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view/firm_qr_view.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view_model/firm_qr_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'firm_mocks.dart';

void main() {
  late MockFirmRepository repo;
  late DateTime now;

  /// Sunucu saati cihazdan 2 saat ileride: kalan süre yalnız sunucunun iki saatinin farkından hesaplanmalı.
  FirmQr qr(String code) {
    final server = DateTime.utc(2026, 12, 11, 12);
    return FirmQr(content: 'https://site/firsat-okut#k=$code', shortCode: code, expiresAt: server.add(const Duration(seconds: 25)), serverNow: server);
  }

  FirmQrViewModel make() => FirmQrViewModel(repo, firmId: 'f1', offerId: 'o1', clock: () => now, autoTick: false);

  setUp(() {
    repo = MockFirmRepository();
    now = DateTime(2026, 12, 11, 10);
  });

  test('kalan süre sunucu farkından; sıfıra inince yenilenir', () async {
    var n = 0;
    when(() => repo.qr('f1', 'o1')).thenAnswer((_) async => Success(qr('${++n}00000')));
    final vm = make();
    await vm.start();
    expect(vm.secondsLeft, 25);
    expect(vm.ringValue, 1.0);

    now = now.add(const Duration(milliseconds: 10500));
    vm.tick();
    expect(vm.secondsLeft, 15, reason: 'yukarı yuvarlanır');
    verify(() => repo.qr('f1', 'o1')).called(1);

    now = now.add(const Duration(seconds: 15));
    vm.tick();
    await pumpEventQueue();
    expect(vm.state.dataOrNull?.shortCode, '200000');
    expect(vm.secondsLeft, 25);
  });

  test('ağ hatasında aralıkla yeniden dener, kalıcı hatada (503 qr_kapali) durur', () async {
    when(() => repo.qr('f1', 'o1')).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.start();
    expect(vm.state, isA<ViewError<FirmQr>>());
    vm.tick();
    verify(() => repo.qr('f1', 'o1')).called(1);
    now = now.add(const Duration(seconds: 5));
    vm.tick();
    await pumpEventQueue();
    verify(() => repo.qr('f1', 'o1')).called(1);

    when(() => repo.qr('f1', 'o1')).thenAnswer((_) async => const Failure(MaintenanceException(code: 'firsat.qr_kapali')));
    now = now.add(const Duration(seconds: 5));
    vm.tick();
    await pumpEventQueue();
    clearInteractions(repo);
    now = now.add(const Duration(minutes: 1));
    vm.tick();
    verifyNever(() => repo.qr(any(), any()));
  });

  test('kısa kod okunaklı biçimde', () {
    expect(formatFirmShortCode('482913'), '482 913');
    expect(formatFirmShortCode('GKF1'), 'GKF1');
  });
}
