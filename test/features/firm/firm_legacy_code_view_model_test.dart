import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/firm/firm.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view_model/firm_legacy_code_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'firm_mocks.dart';

void main() {
  late MockFirmRepository repo;
  const active = FirmCodeCheck(valid: true, status: 'AKTIF', message: 'Kod geçerli', requestId: 'r1', offerTitle: 'Filtre kahve');
  const used = FirmCodeCheck(valid: true, status: 'KULLANILDI', message: 'Kullanıldı', requestId: 'r1');

  setUp(() => repo = MockFirmRepository());

  test('doğrula → kullan: aynı kod ve fırsatla gönderilir, kullanım listesi yenilenir', () async {
    when(() => repo.verifyLegacyCode('f1', code: 'GKF-123', offerId: 'o1')).thenAnswer((_) async => const Success(active));
    when(() => repo.useLegacyCode('f1', code: 'GKF-123', offerId: 'o1')).thenAnswer((_) async => const Success(used));
    var refreshed = 0;
    final vm = FirmLegacyCodeViewModel(repo, firmId: 'f1', onUsed: () => refreshed++);
    await vm.verify(' GKF-123 ', offerId: 'o1');
    expect(vm.result?.usable, isTrue);
    await vm.markUsed();
    expect(vm.result?.usable, isFalse);
    expect(refreshed, 1);
  });

  test('kullanılmış kod işaretlenemez; boş kod istek atmaz; hata kodu tutulur', () async {
    when(() => repo.verifyLegacyCode('f1', code: '123456')).thenAnswer((_) async => const Success(used));
    final vm = FirmLegacyCodeViewModel(repo, firmId: 'f1');
    await vm.verify('   ');
    verifyNever(() => repo.verifyLegacyCode(any(), code: any(named: 'code'), offerId: any(named: 'offerId')));
    await vm.verify('123456');
    await vm.markUsed();
    verifyNever(() => repo.useLegacyCode(any(), code: any(named: 'code'), offerId: any(named: 'offerId')));

    when(() => repo.verifyLegacyCode('f1', code: '654321')).thenAnswer(
      (_) async => const Failure(ValidationException(code: 'firsat.firsat_secilmeli')),
    );
    await vm.verify('654321');
    expect(vm.result, isNull);
    expect(vm.error?.code, 'firsat.firsat_secilmeli');
    vm.clear();
    expect(vm.error, isNull);
  });
}
