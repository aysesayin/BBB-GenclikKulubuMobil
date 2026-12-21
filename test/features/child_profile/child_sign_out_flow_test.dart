import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_sign_out.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/child_profile_service.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/child_sign_out_flow.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _linked = ChildAccess(isChild: true, linkPath: ChildLinkPath.code, logoutApprovalRequired: true, pinSet: true);
const _assigned = ChildAccess(isChild: true, linkPath: ChildLinkPath.assign, logoutApprovalRequired: true);
const _selfLogin = ChildAccess(isChild: true, linkPath: ChildLinkPath.selfLogin);

/// Kişinin istediği çıkışın yolu: veli bağlamış çocuk → PIN/veli onayı ekranı (token'lar silinmez); KENDI_GIRISI ve
/// yetişkin → düz çıkış; düz çıkış 403 `cocuk.cikis_onayi_gerekli` alırsa oturum açık kalır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SecureStorage secure;
  late SessionController session;
  late int remoteCalls;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    secure = SecureStorage();
    session = SessionController(secure: secure, cache: await CacheStore.create());
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'c1', firstName: 'Ece', lastName: 'K'));
    remoteCalls = 0;
    session.setRemoteSignOut(() async => remoteCalls++);
  });

  test('yol kararı: KOD/ATA → onay ekranı; KENDI_GIRISI ve yetişkin → düz çıkış', () {
    expect(ChildSignOutFlow.pathFor(_linked), SignOutPath.childApproval);
    expect(ChildSignOutFlow.pathFor(_assigned), SignOutPath.childApproval);
    expect(ChildSignOutFlow.pathFor(_selfLogin), SignOutPath.plain);
    expect(ChildSignOutFlow.pathFor(ChildAccess.adult), SignOutPath.plain);
    expect(ChildSignOutFlow.needsApproval(_linked), isTrue);
    expect(ChildSignOutFlow.needsApproval(ChildAccess.adult), isFalse);
  });

  test("veli bağlamış çocuk: düz çıkış çağrılmaz, token'lar ve oturum kalır", () async {
    expect(await ChildSignOutFlow.run(session: session, access: _linked), SignOutOutcome.approvalRequired);
    expect(remoteCalls, 0);
    expect(session.isAuthenticated, isTrue);
    expect(await secure.refreshToken, 'r');
  });

  for (final (name, access) in [('KENDI_GIRISI', _selfLogin), ('yetişkin', ChildAccess.adult)]) {
    test('$name: düz çıkış (sunucu + yerel)', () async {
      expect(await ChildSignOutFlow.run(session: session, access: access), SignOutOutcome.signedOut);
      expect(remoteCalls, 1);
      expect(session.isGuest, isTrue);
      expect(await secure.refreshToken, isNull);
    });
  }

  test('düz çıkış 403 cikis_onayi_gerekli (erişim eskiydi): yerel oturum silinmez, onay ekranı istenir', () async {
    session.setRemoteSignOut(() async => throw const ChildLogoutApprovalRequired());
    expect(await ChildSignOutFlow.run(session: session, access: ChildAccess.adult), SignOutOutcome.approvalRequired);
    expect(session.isAuthenticated, isTrue);
    expect(await secure.accessToken, 'a');
    expect(await secure.refreshToken, 'r');
  });

  test('başka uzak çıkış hatası çıkışı engellemez (bugünkü kural)', () async {
    session.setRemoteSignOut(() async => throw StateError('ağ'));
    expect(await session.signOutEverywhere(), SignOutOutcome.signedOut);
    expect(session.isGuest, isTrue);
  });

  test('sunucu oturumu zaten kapattıysa (yenileme reddi) yerel çıkış olduğu gibi', () async {
    await session.signOut();
    expect(session.isGuest, isTrue);
    expect(remoteCalls, 0);
  });

  test('onaylı çocuk çıkışı (signOutConfirmed): kancanın yenileme reddi "velin kaldırdı" nedeni bırakmaz', () async {
    session.addBeforeSignOut(() async => session.noteRejection(code: 'oturum.gecersiz', cause: ChildProfileCodes.sessionClosed));
    await session.signOutConfirmed();
    expect(session.isGuest, isTrue);
    expect(session.signOutReason, isNull);
    expect(await secure.refreshToken, isNull);
  });

  group('repository: çıkış uçları bu cihazın refresh token\'ını taşır', () {
    test('token yoksa istek atılmaz, 401 oturum.gecersiz', () async {
      await secure.clearTokens();
      final repo = ChildProfileRepositoryImpl(_RecordingService(), secure: secure);
      final r = await repo.signOutWithPin('2580');
      expect(r.errorOrNull, isA<UnauthorizedException>().having((e) => e.code, 'code', 'oturum.gecersiz'));
    });

    test('token gövdeye gider', () async {
      final service = _RecordingService();
      final repo = ChildProfileRepositoryImpl(service, secure: secure);
      await repo.signOutWithPin('2580');
      await repo.requestSignOut();
      await repo.signOutWithCode('i1', '123456');
      expect(service.tokens, ['r', 'r', 'r']);
    });
  });

  group('mock çıkış sunucusu (fixture\'lar)', () {
    late DateTime now;
    MockChildSignOut make({bool pinSet = true}) =>
        MockChildSignOut(pinSet: pinSet, latency: Duration.zero, clock: () => now, approveAfterPolls: 2);

    setUp(() => now = DateTime.utc(2026, 12, 21, 10));

    test('PIN: doğru → çıkış; yanlış → kalanDeneme azalır; 5 yanlışta kilit; 0000 → hemen kilit', () async {
      final m = make();
      expect(await m.pin(MockChildSignOut.okPin), isA<Success<void>>());
      final wrong = (await m.pin('1111')).errorOrNull!;
      expect(wrong.code, ChildProfileCodes.pinWrong);
      expect(wrong.extras[ChildProfileCodes.remainingAttemptsExtra], 4);
      for (var i = 0; i < 3; i++) {
        await m.pin('1111');
      }
      final locked = (await m.pin('1111')).errorOrNull!;
      expect(locked.code, ChildProfileCodes.pinLocked);
      expect(DateTime.parse(locked.extras[ChildProfileCodes.lockedUntilExtra]! as String), now.add(MockChildSignOut.lockFor));
      expect((await m.pin(MockChildSignOut.okPin)).errorOrNull?.code, ChildProfileCodes.pinLocked, reason: 'kilitte doğru PIN de');
      now = now.add(const Duration(minutes: 16));
      expect(await m.pin(MockChildSignOut.okPin), isA<Success<void>>());

      expect((await make().pin(MockChildSignOut.lockedPin)).errorOrNull?.code, ChildProfileCodes.pinLocked);
      expect((await make(pinSet: false).pin(MockChildSignOut.okPin)).errorOrNull?.code, ChildProfileCodes.pinNotSet);
    });

    test('istek: aynı istek döner, yoklamada BEKLIYOR → ONAYLANDI; süre dolunca SURESI_DOLDU', () async {
      final m = make();
      final a = (await m.request()).dataOrNull!;
      final b = (await m.request()).dataOrNull!;
      expect(b.id, a.id);
      expect((await m.status(a.id)).dataOrNull?.status, ChildSignOutRequestStatus.pending);
      expect((await m.status(a.id)).dataOrNull?.status, ChildSignOutRequestStatus.approved);

      final c = (await m.request()).dataOrNull!;
      now = now.add(MockChildSignOut.requestLifetime);
      expect((await m.status(c.id)).dataOrNull?.status, ChildSignOutRequestStatus.expired);
      expect((await m.status('baska')).errorOrNull?.code, ChildProfileCodes.logoutRequestMissing);
    });

    test('kod: doğru → çıkış; yanlış kod_gecersiz; 5 yanlışta istek yanar (404)', () async {
      final m = make();
      final r = (await m.request()).dataOrNull!;
      for (var i = 0; i < 4; i++) {
        expect((await m.code(r.id, '000000')).errorOrNull?.code, ChildProfileCodes.codeInvalid);
      }
      expect((await m.code(r.id, '000000')).errorOrNull, isA<NotFoundException>());
      expect((await m.code(r.id, MockChildSignOut.okCode)).errorOrNull, isA<NotFoundException>());
      final again = (await m.request()).dataOrNull!;
      expect(await m.code(again.id, MockChildSignOut.okCode), isA<Success<void>>());
    });
  });
}

class _RecordingService implements ChildProfileService {
  final tokens = <String>[];

  @override
  Future<ApiResult<ChildAccess>> access() async => const Success(ChildAccess.adult);

  @override
  Future<ApiResult<ChildSignOutRequest>> signOutRequestStatus(String requestId) async =>
      Success(ChildSignOutRequest(id: requestId, status: ChildSignOutRequestStatus.pending, expiresAt: DateTime.utc(2030)));

  @override
  Future<ApiResult<void>> signOutWithPin({required String refreshToken, required String pin}) async {
    tokens.add(refreshToken);
    return const Success(null);
  }

  @override
  Future<ApiResult<ChildSignOutRequest>> requestSignOut({required String refreshToken}) async {
    tokens.add(refreshToken);
    return Success(ChildSignOutRequest(id: 'i1', status: ChildSignOutRequestStatus.pending, expiresAt: DateTime.utc(2030)));
  }

  @override
  Future<ApiResult<void>> signOutWithCode({required String requestId, required String refreshToken, required String code}) async {
    tokens.add(refreshToken);
    return const Success(null);
  }
}
