import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/link/view_model/child_setup_view_model.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'child_link_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeChildLinkRepository repo;
  late SessionController session;
  late ChildSetupViewModel vm;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    repo = FakeChildLinkRepository();
    session = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
    await session.restore();
    vm = ChildSetupViewModel(repo, session: session);
  });

  tearDown(() => vm.dispose());

  test('elle kod: yalnız kod gider; başarı → done', () async {
    await vm.submitCode('482 913');
    expect(repo.linkCalls.single, (code: '482913', linkId: null));
    expect(vm.done, isTrue);
    expect(vm.issue, isNull);
  });

  test('6 rakam değilse istek gitmez', () async {
    await vm.submitCode('4829');
    expect(repo.linkCalls, isEmpty);
    expect(vm.issue, ChildSetupIssue.codeFormat);
    vm.codeChanged();
    expect(vm.issue, isNull);
  });

  test('QR: baglamaId + kod gider; okuyucu kapanır', () async {
    final close = vm.onScanned('gkcocuk:1:0193d0000000700080000000000ada01:482913');
    await Future<void>.delayed(Duration.zero);
    expect(close, isTrue);
    expect(repo.linkCalls.single, (code: '482913', linkId: '0193d000-0000-7000-8000-0000000ada01'));
    expect(vm.done, isTrue);
  });

  test('QR: başka QR yok sayılır (ipucu, okuyucu açık); bilinmeyen sürüm → güncelle', () {
    expect(vm.onScanned('https://ornek.com'), isFalse);
    expect(vm.scanIgnored, isTrue);
    expect(repo.linkCalls, isEmpty);
    expect(vm.onScanned('gkcocuk:2:0193d0000000700080000000000ada01:482913'), isTrue);
    expect(vm.issue, ChildSetupIssue.outdatedQr);
    expect(vm.scanIgnored, isFalse);
    expect(repo.linkCalls, isEmpty);
  });

  group('hatalar', () {
    final cases = <AppException, ChildSetupIssue>{
      const ValidationException(code: ChildProfileCodes.codeInvalid): ChildSetupIssue.codeInvalid,
      const ValidationException(code: ChildProfileCodes.attemptsExceeded): ChildSetupIssue.attemptsExceeded,
      const ValidationException(code: ChildProfileCodes.adult): ChildSetupIssue.adult,
      const ForbiddenException(code: 'vatandas.yasakli'): ChildSetupIssue.banned,
      const RateLimitException(): ChildSetupIssue.rateLimited,
      const NetworkException(): ChildSetupIssue.other,
    };
    for (final MapEntry(key: error, value: issue) in cases.entries) {
      test('${error.code ?? error.runtimeType} → $issue', () async {
        repo.links.add(Failure(error));
        await vm.submitCode('482913');
        expect(vm.issue, issue);
        expect(vm.done, isFalse);
        expect(vm.canRetry, isFalse);
        expect(vm.failure, issue == ChildSetupIssue.other ? error : isNull);
      });
    }

    test('cihaz_siniri: cihaz listesi; aynı kodla yeniden denenir', () async {
      repo.links.add(const Failure(deviceLimitError));
      vm.onScanned('gkcocuk:1:0193d0000000700080000000000ada01:482913');
      await Future<void>.delayed(Duration.zero);
      expect(vm.issue, ChildSetupIssue.deviceLimit);
      expect(vm.deviceLimit?.limit, 3);
      expect(vm.deviceLimit?.devices.map((d) => d.deviceName), ['Redmi Note 13', 'iPad']);
      expect(vm.canRetry, isTrue);
      await vm.retry();
      expect(repo.linkCalls.last, (code: '482913', linkId: '0193d000-0000-7000-8000-0000000ada01'));
      expect(vm.done, isTrue);
    });

    test('409 oturum_acik → önce çıkış; çıkınca uyarı kalkar', () async {
      repo.links.add(const Failure(ConflictException(code: ChildProfileCodes.sessionOpen)));
      await vm.submitCode('482913');
      expect(vm.issue, ChildSetupIssue.sessionOpen);
      expect(vm.needsSignOut, isTrue);
      await session.signOut();
      expect(vm.needsSignOut, isFalse);
      expect(vm.issue, isNull);
    });
  });

  test('oturum açıksa önce çıkış; istek gitmez', () async {
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'v', firstName: 'A', lastName: 'B'));
    expect(vm.needsSignOut, isTrue);
    await vm.submitCode('482913');
    expect(repo.linkCalls, isEmpty);
    expect(vm.issue, ChildSetupIssue.sessionOpen);
  });
}
