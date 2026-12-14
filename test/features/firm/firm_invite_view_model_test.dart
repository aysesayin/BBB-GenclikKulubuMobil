import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/firm/firm.dart';
import 'package:bbb_genclik_kulubu_app/features/firm/view_model/firm_invite_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'firm_mocks.dart';

void main() {
  late MockFirmRepository repo;
  final code = 'A' * 40 + '_-9';

  setUp(() {
    repo = MockFirmRepository();
    when(() => repo.inviteInfo(code)).thenAnswer(
      (_) async => Success(FirmInvite(firmName: 'Kahve Durağı', personName: 'Ayşe', expiresAt: DateTime(2026, 12, 14))),
    );
  });

  test('kod: sitenin bağlantısından (#k=), uygulama yolundan (?k=) ya da düz; 43 karakter base64url değilse yok', () {
    expect(FirmInviteViewModel.parseCode('https://bbbgenclikkulubu.com/firma/davet#k=$code'), code);
    expect(FirmInviteViewModel.parseCode('/firma/davet?k=$code'), code);
    expect(FirmInviteViewModel.parseCode('  $code '), code);
    expect(FirmInviteViewModel.parseCode('https://site/firma/davet#k=kisa'), isNull);
    expect(FirmInviteViewModel.parseCode('${code}x'), isNull);
    expect(FirmInviteViewModel.parseCode(''), isNull);
  });

  test('bağlantıyla açılınca bilgi; kabul edilince firma', () async {
    when(() => repo.acceptInvite(code)).thenAnswer((_) async => const Success(FirmSummary(id: 'f1', name: 'Kahve Durağı')));
    final vm = FirmInviteViewModel(repo, code: code);
    await vm.start();
    expect(vm.step, FirmInviteStep.ready);
    expect(vm.invite?.personName, 'Ayşe');
    await vm.accept();
    expect(vm.step, FirmInviteStep.done);
    expect(vm.firm?.id, 'f1');
    expect(vm.alreadyMemberResult, isFalse);
  });

  test('bağlantısız açılış kod ister; geçersiz biçim istek atmadan "geçersiz davet"', () async {
    final vm = FirmInviteViewModel(repo);
    await vm.start();
    expect(vm.step, FirmInviteStep.enterCode);
    await vm.submit('yanlis');
    expect(vm.step, FirmInviteStep.failed);
    expect(vm.error?.code, FirmInviteViewModel.invalidCode);
    verifyNever(() => repo.inviteInfo(any()));
    vm.reset();
    await vm.submit('https://site/firma/davet#k=$code');
    expect(vm.step, FirmInviteStep.ready);
  });

  test('süresi dolmuş davet ve zaten yetkili (409)', () async {
    when(() => repo.inviteInfo(code)).thenAnswer((_) async => const Failure(ValidationException(code: 'firma.davet_suresi_doldu')));
    final vm = FirmInviteViewModel(repo, code: code);
    await vm.start();
    expect((vm.step, vm.error?.code), (FirmInviteStep.failed, FirmInviteViewModel.expired));

    when(() => repo.inviteInfo(code)).thenAnswer((_) async => const Success(FirmInvite(firmName: 'Kahve Durağı')));
    when(() => repo.acceptInvite(code)).thenAnswer((_) async => const Failure(ConflictException(code: 'firma.zaten_yetkili')));
    await vm.submit(code);
    await vm.accept();
    expect(vm.step, FirmInviteStep.done);
    expect(vm.alreadyMemberResult, isTrue);
  });
}
