import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_sign_out.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/view_model/child_sign_out_view_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Elle yanıtlanan depo: her çağrı kaydedilir, yanıt sıradaki [ApiResult] ya da varsayılan.
class _Repo implements ChildProfileRepository {
  final pins = <String>[];
  final codes = <String>[];
  int requests = 0, statuses = 0;
  ApiResult<void> pinResult = const Success(null);
  ApiResult<void> codeResult = const Success(null);
  ApiResult<ChildSignOutRequest>? requestResult;
  final statusResults = <ApiResult<ChildSignOutRequest>>[];

  @override
  Future<ApiResult<ChildAccess>> access() async => const Success(ChildAccess.adult);

  @override
  Future<ApiResult<void>> signOutWithPin(String pin) async {
    pins.add(pin);
    return pinResult;
  }

  @override
  Future<ApiResult<ChildSignOutRequest>> requestSignOut() async {
    requests++;
    return requestResult!;
  }

  @override
  Future<ApiResult<ChildSignOutRequest>> signOutRequestStatus(String requestId) async {
    statuses++;
    return statusResults.isEmpty ? requestResult! : statusResults.removeAt(0);
  }

  @override
  Future<ApiResult<void>> signOutWithCode(String requestId, String code) async {
    codes.add(code);
    return codeResult;
  }
}

final _t0 = DateTime.utc(2026, 12, 21, 10);
ChildSignOutRequest _req(ChildSignOutRequestStatus s, {String id = 'i1'}) =>
    ChildSignOutRequest(id: id, status: s, expiresAt: _t0.add(const Duration(minutes: 10)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Repo repo;
  late int signedOut;
  late DateTime now;

  ChildSignOutViewModel make({bool pinSet = true}) => ChildSignOutViewModel(
    repo,
    pinSet: pinSet,
    now: () => now,
    onSignedOut: () async => signedOut++,
  );

  setUp(() {
    repo = _Repo();
    signedOut = 0;
    now = _t0;
  });

  group('PIN', () {
    test('doğru PIN → sunucu 204 → yerel çıkış bir kez', () async {
      final vm = make();
      await vm.submitPin('2580');
      expect(repo.pins, ['2580']);
      expect(vm.done, isTrue);
      expect(signedOut, 1);
      await vm.submitPin('2580');
      expect(repo.pins, hasLength(1), reason: 'bitti: yeni istek gitmez');
    });

    test('4–6 rakam değilse istek gitmez', () async {
      final vm = make();
      for (final bad in ['', '123', '1234567', '12a4']) {
        await vm.submitPin(bad);
        expect(vm.pinMissing, isTrue, reason: bad);
      }
      expect(repo.pins, isEmpty);
      vm.pinChanged();
      expect(vm.pinMissing, isFalse);
    });

    test('pin_hatali + kalanDeneme gösterilir; çıkış olmaz', () async {
      repo.pinResult = const Failure(ValidationException(code: ChildProfileCodes.pinWrong, extras: {'kalanDeneme': 3}));
      final vm = make();
      await vm.submitPin('1111');
      expect(vm.pinWrong, isTrue);
      expect(vm.remainingAttempts, 3);
      expect(vm.done, isFalse);
      expect(signedOut, 0);
    });

    test('pin_kilitli + kilitBitis: alan kilitli, geri sayım, süre dolunca açılır', () async {
      repo.pinResult = Failure(
        ValidationException(
          code: ChildProfileCodes.pinLocked,
          extras: {'kilitBitis': _t0.add(const Duration(minutes: 15)).toIso8601String()},
        ),
      );
      final vm = make();
      await vm.submitPin('1111');
      expect(vm.locked, isTrue);
      expect(vm.lockLeft(), const Duration(minutes: 15));
      now = _t0.add(const Duration(minutes: 14, seconds: 30));
      expect(vm.lockLeft(), const Duration(seconds: 30));
      await vm.submitPin('2580');
      expect(repo.pins, hasLength(1), reason: 'kilitliyken istek gitmez');
      now = _t0.add(const Duration(minutes: 15, seconds: 1));
      expect(vm.locked, isFalse);
      expect(vm.lockLeft(), Duration.zero);
      repo.pinResult = const Success(null);
      await vm.submitPin('2580');
      expect(vm.done, isTrue);
    });

    test('pin_tanimsiz → PIN alanı kalkar, yalnız "Velimden iste"', () async {
      repo.pinResult = const Failure(ValidationException(code: ChildProfileCodes.pinNotSet));
      final vm = make();
      await vm.submitPin('2580');
      expect(vm.pinAvailable, isFalse);
      expect(vm.pinNotSet, isTrue);
      expect(vm.mode, ChildSignOutMode.parent);
      vm.showMode(ChildSignOutMode.pin);
      expect(vm.mode, ChildSignOutMode.parent, reason: 'PIN yokken PIN moduna geçilmez');
    });

    test('pinSet false → baştan yalnız "Velimden iste"; PIN gönderilmez', () async {
      final vm = make(pinSet: false);
      expect(vm.pinAvailable, isFalse);
      expect(vm.mode, ChildSignOutMode.parent);
      await vm.submitPin('2580');
      expect(repo.pins, isEmpty);
    });

    test('401 oturum.gecersiz → oturum yok, yerel çıkış', () async {
      repo.pinResult = const Failure(UnauthorizedException(code: 'oturum.gecersiz'));
      final vm = make();
      await vm.submitPin('2580');
      expect(vm.done, isTrue);
      expect(signedOut, 1);
    });

    test('ağ hatası genel uyarıdır, çıkış olmaz', () async {
      repo.pinResult = const Failure(NetworkException());
      final vm = make();
      await vm.submitPin('2580');
      expect(vm.error, isA<NetworkException>());
      expect(vm.done, isFalse);
    });
  });

  group('Velimden iste', () {
    testWidgets('BEKLIYOR → 5 sn yoklama → ONAYLANDI → yerel çıkış, yoklama durur', (tester) async {
      repo
        ..requestResult = Success(_req(ChildSignOutRequestStatus.pending))
        ..statusResults.addAll([
          Success(_req(ChildSignOutRequestStatus.pending)),
          Success(_req(ChildSignOutRequestStatus.approved)),
        ]);
      final vm = make();
      unawaited(vm.askParent());
      await tester.pump();
      expect(vm.waiting, isTrue);
      expect(vm.polling, isTrue);
      expect(vm.requestLeft(), const Duration(minutes: 10));
      await tester.pump(const Duration(seconds: 5));
      expect(repo.statuses, 1);
      expect(vm.done, isFalse);
      await tester.pump(const Duration(seconds: 5));
      expect(repo.statuses, 2);
      expect(vm.done, isTrue);
      expect(signedOut, 1);
      expect(vm.polling, isFalse);
      await tester.pump(const Duration(seconds: 30));
      expect(repo.statuses, 2);
      vm.dispose();
    });

    testWidgets('SURESI_DOLDU → yeni istek önerilir, yoklama durur; yeniden istek aynı akışı açar', (tester) async {
      repo
        ..requestResult = Success(_req(ChildSignOutRequestStatus.pending))
        ..statusResults.add(Success(_req(ChildSignOutRequestStatus.expired)));
      final vm = make();
      unawaited(vm.askParent());
      await tester.pump(const Duration(seconds: 5));
      expect(vm.requestExpired, isTrue);
      expect(vm.polling, isFalse);
      unawaited(vm.askParent());
      await tester.pump();
      expect(repo.requests, 2);
      expect(vm.requestExpired, isFalse);
      expect(vm.polling, isTrue);
      vm.dispose();
    });

    testWidgets('404 cikis_istegi_yok → süresi doldu sayılır', (tester) async {
      repo
        ..requestResult = Success(_req(ChildSignOutRequestStatus.pending))
        ..statusResults.add(const Failure(NotFoundException(code: ChildProfileCodes.logoutRequestMissing)));
      final vm = make();
      unawaited(vm.askParent());
      await tester.pump(const Duration(seconds: 5));
      expect(vm.requestExpired, isTrue);
      expect(vm.polling, isFalse);
      vm.dispose();
    });

    testWidgets('yoklamada ağ hatası sessiz, yoklama sürer; 401 → yerel çıkış', (tester) async {
      repo
        ..requestResult = Success(_req(ChildSignOutRequestStatus.pending))
        ..statusResults.addAll([
          const Failure(NetworkException()),
          const Failure(UnauthorizedException(code: 'oturum.gecersiz')),
        ]);
      final vm = make();
      unawaited(vm.askParent());
      await tester.pump(const Duration(seconds: 5));
      expect(vm.error, isNull);
      expect(vm.polling, isTrue);
      await tester.pump(const Duration(seconds: 5));
      expect(vm.done, isTrue);
      expect(signedOut, 1);
      vm.dispose();
    });

    testWidgets('ekran görünmezken ve uygulama arka plandayken yoklama durur; dönünce hemen sorulur', (tester) async {
      repo.requestResult = Success(_req(ChildSignOutRequestStatus.pending));
      final vm = make();
      unawaited(vm.askParent());
      await tester.pump();
      expect(vm.polling, isTrue);

      vm.setVisible(false);
      expect(vm.polling, isFalse);
      await tester.pump(const Duration(seconds: 30));
      expect(repo.statuses, 0);
      vm.setVisible(true);
      await tester.pump();
      expect(repo.statuses, 1, reason: 'görünür olunca hemen bir kez');
      expect(vm.polling, isTrue);

      final binding = TestWidgetsFlutterBinding.instance;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(vm.polling, isFalse);
      await tester.pump(const Duration(seconds: 30));
      expect(repo.statuses, 1);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(repo.statuses, 2, reason: 'öne gelince hemen bir kez');
      expect(vm.polling, isTrue);
      vm.dispose();
      expect(vm.polling, isFalse);
    });

    test('aynı istek döner: ikinci basış yeni istek kimliği açmaz', () async {
      repo.requestResult = Success(_req(ChildSignOutRequestStatus.pending));
      final vm = make();
      await vm.askParent();
      await vm.askParent();
      expect(vm.request?.id, 'i1');
      vm.dispose();
    });

    test('istek hemen ONAYLANDI dönerse (veli önceden onayladı) çıkış', () async {
      repo.requestResult = Success(_req(ChildSignOutRequestStatus.approved));
      final vm = make();
      await vm.askParent();
      expect(vm.done, isTrue);
      expect(signedOut, 1);
      vm.dispose();
    });
  });

  group('Velinin kodu', () {
    Future<ChildSignOutViewModel> waiting() async {
      repo.requestResult = Success(_req(ChildSignOutRequestStatus.pending));
      final vm = make();
      await vm.askParent();
      addTearDown(vm.dispose);
      return vm;
    }

    test('6 rakam değilse gitmez; doğru kod → çıkış', () async {
      final vm = await waiting();
      await vm.submitCode('12345');
      expect(vm.codeMissing, isTrue);
      expect(repo.codes, isEmpty);
      await vm.submitCode('123 456');
      expect(repo.codes, ['123456']);
      expect(vm.done, isTrue);
      expect(signedOut, 1);
    });

    test('kod_gecersiz → kod hatası; 5. yanlışta 404 → süresi doldu', () async {
      final vm = await waiting();
      repo.codeResult = const Failure(ValidationException(code: ChildProfileCodes.codeInvalid));
      await vm.submitCode('000000');
      expect(vm.codeWrong, isTrue);
      expect(vm.done, isFalse);
      repo.codeResult = const Failure(NotFoundException(code: ChildProfileCodes.logoutRequestMissing));
      await vm.submitCode('000000');
      expect(vm.requestExpired, isTrue);
      expect(vm.polling, isFalse);
      await vm.submitCode('123456');
      expect(repo.codes, hasLength(2), reason: 'yanan istekte kod gönderilmez');
    });

    test('401 → yerel çıkış', () async {
      final vm = await waiting();
      repo.codeResult = const Failure(UnauthorizedException(code: 'oturum.gecersiz'));
      await vm.submitCode('123456');
      expect(vm.done, isTrue);
    });
  });
}
