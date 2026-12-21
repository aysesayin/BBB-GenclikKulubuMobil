import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_ops.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_approval.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/child_approval_inbox_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/child_approval_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/children_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

const _deniz = ChildProfile(id: 'chd-deniz', displayName: 'Deniz S.', initial: 'D', age: 9);
const _can = ChildProfile(id: 'chd-can', displayName: 'Can Ö.', initial: 'C', age: 7);

const _sms = ChildApprovalParent(selectionId: 'sec-1', maskedName: 'Ay** Yı****', phoneEnding: '42', codeChannel: 'sms');
const _accountOnly = ChildApprovalParent(selectionId: 'sec-2', maskedName: 'Me*** Ka**');

const _pendingSms = ChildApprovalRequest(
  id: 'req-1',
  status: ChildApprovalStatus.pending,
  parentMaskedName: 'Ay** Yı****',
  codeChannel: 'sms',
  codeSent: true,
  resendSeconds: 90,
);

const _approved = ChildApprovalRequest(
  id: 'req-1',
  status: ChildApprovalStatus.approved,
  profileId: 'chd-can',
  children: [_deniz, _can],
);

AppException _problem(String code, {Map<String, Object?> extras = const {}}) => switch (code) {
  ChildApprovalCodes.codeInvalid || ChildApprovalCodes.codeExpired => ValidationException(code: code, extras: extras),
  ChildApprovalCodes.selectionInvalid => ValidationException(code: code),
  ChildApprovalCodes.notFound => NotFoundException(code: code),
  'merkezi_kimlik.yeniden_giris' => ValidationException(code: code),
  _ => ConflictException(code: code, extras: extras),
};

void main() {
  // Bekleme adımındaki yoklama uygulama yaşam döngüsünü dinler.
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockProfileRepository repo;

  setUpAll(registerProfileFallbacks);

  setUp(() {
    repo = MockProfileRepository();
    when(() => repo.children()).thenAnswer((_) async => const Success([_deniz]));
    when(() => repo.accountOperations()).thenAnswer((_) async => const Success(AccountOps.allOpen));
  });

  group('ChildrenViewModel — 409 veli_onayi_gerekli', () {
    late ChildrenViewModel vm;

    setUp(() {
      vm = ChildrenViewModel(repo, clock: () => DateTime(2026, 10, 16), keyFactory: () => 'k', reconnect: () async => null);
    });

    void stubAdd(ApiResult<ChildAddResult> r) => when(
      () => repo.addChild(
        tckn: any(named: 'tckn'),
        birthDate: any(named: 'birthDate'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => r);

    test('veli listesi gelirse akış bir kez açılır; form uyarısı yok, beyan sıfırlanır', () async {
      await vm.load();
      vm.setDeclared(true);
      stubAdd(
        Failure(
          _problem(
            ChildApprovalCodes.needed,
            extras: {
              ChildApprovalCodes.parentsExtra: [
                {'secimKimligi': 'sec-1', 'maskeliAd': 'Ay** Yı****', 'telefonSonu': '42', 'kodKanali': 'sms'},
              ],
            },
          ),
        ),
      );
      expect(await vm.add(tckn: validTckn, birthDate: '10.03.2019'), isNull);
      expect(vm.error, isNull);
      expect(vm.issue, isNull);
      expect(vm.declared, isFalse);
      final parents = vm.takeApprovalParents();
      expect(parents!.single.selectionId, 'sec-1');
      expect(vm.takeApprovalParents(), isNull);
    });

    test('veli listesi boşsa yalnız uyarı (hata) kalır', () async {
      await vm.load();
      vm.setDeclared(true);
      stubAdd(Failure(_problem(ChildApprovalCodes.needed, extras: const {ChildApprovalCodes.parentsExtra: <Object>[]})));
      await vm.add(tckn: validTckn, birthDate: '10.03.2019');
      expect(vm.takeApprovalParents(), isNull);
      expect(vm.error?.code, ChildApprovalCodes.needed);
    });

    test('akış sonucu: onaylanınca eşitlenmiş liste; izin yetmezse ekleme "yeniden giriş"', () async {
      await vm.load();
      vm.finishApproval(const ChildApprovalResult(ChildApprovalOutcome.approved, request: _approved));
      expect((vm.state as ViewSuccess<List<ChildProfile>>).data, [_deniz, _can]);
      vm.finishApproval(const ChildApprovalResult(ChildApprovalOutcome.reconnect));
      expect(vm.addState, AccountOpState.reconnect);
    });
  });

  group('ChildApprovalViewModel', () {
    var keys = 0;
    var now = DateTime(2026, 12, 14, 10);

    ChildApprovalViewModel make({List<ChildApprovalParent> parents = const [_sms, _accountOnly]}) => ChildApprovalViewModel(
      repo,
      parents: parents,
      keyFactory: () => 'k${++keys}',
      now: () => now,
      pollEvery: const Duration(hours: 1),
    );

    setUp(() {
      keys = 0;
      now = DateTime(2026, 12, 14, 10);
    });

    void stubRequest(ApiResult<ChildApprovalRequest> r) => when(
      () => repo.requestChildApproval(selectionId: any(named: 'selectionId'), idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer((_) async => r);

    List<String> sentKeys() => verify(
      () => repo.requestChildApproval(selectionId: any(named: 'selectionId'), idempotencyKey: captureAny(named: 'idempotencyKey')),
    ).captured.cast<String>();

    test('ilk veli seçili; SMS ile kod gittiyse kod adımı ve yeniden gönderim sayacı', () async {
      final vm = make();
      expect(vm.selectedId, 'sec-1');
      stubRequest(const Success(_pendingSms));
      await vm.requestApproval();
      expect(vm.step, ChildApprovalStep.code);
      expect(vm.parentName, 'Ay** Yı****');
      expect(vm.resendIn(), 90);
      now = now.add(const Duration(seconds: 91));
      expect(vm.resendIn(), 0);
      vm.dispose();
    });

    test('kod gönderilemeyen veli → bekleme adımı; elle durum sorulunca "henüz onaylamadı" notu', () async {
      final vm = make()..select('sec-2');
      stubRequest(const Success(ChildApprovalRequest(id: 'req-2', status: ChildApprovalStatus.pending)));
      await vm.requestApproval();
      expect(vm.step, ChildApprovalStep.waiting);
      when(() => repo.childApprovalStatus('req-2')).thenAnswer(
        (_) async => const Success(ChildApprovalRequest(id: 'req-2', status: ChildApprovalStatus.pending)),
      );
      await vm.checkStatus();
      expect(vm.note, ChildApprovalNote.stillPending);
      expect(vm.result, isNull);
      vm.dispose();
    });

    test('ağ hatasından sonra aynı seçim aynı anahtarı taşır; sunucu reddinde yeni anahtar', () async {
      final vm = make();
      stubRequest(const Failure(NetworkException()));
      await vm.requestApproval();
      expect(vm.error, isA<NetworkException>());
      await vm.requestApproval();
      stubRequest(Failure(_problem(ChildApprovalCodes.parentLimit)));
      await vm.requestApproval();
      await vm.requestApproval();
      expect(sentKeys(), ['k1', 'k1', 'k1', 'k2']);
      expect(vm.error?.code, ChildApprovalCodes.parentLimit);
      vm.dispose();
    });

    test('kod: yerel doğrulama; hatalı kod `kalanDeneme` ile alanda; doğru kod → onaylandı', () async {
      final vm = make();
      stubRequest(const Success(_pendingSms));
      await vm.requestApproval();

      await vm.submitCode('12');
      expect(vm.codeMissing, isTrue);
      verifyNever(() => repo.submitChildApprovalCode(any(), any()));

      when(() => repo.submitChildApprovalCode('req-1', '123456')).thenAnswer(
        (_) async => Failure(_problem(ChildApprovalCodes.codeInvalid, extras: const {ChildApprovalCodes.remainingTriesExtra: 2})),
      );
      await vm.submitCode('123 456');
      expect(vm.codeMissing, isFalse);
      expect(vm.codeError?.extras[ChildApprovalCodes.remainingTriesExtra], 2);
      expect(vm.result, isNull);

      when(() => repo.submitChildApprovalCode('req-1', '654321')).thenAnswer((_) async => const Success(_approved));
      await vm.submitCode('654321');
      expect(vm.result?.outcome, ChildApprovalOutcome.approved);
      expect(vm.result?.request?.added, _can);
      vm.dispose();
    });

    test('kod gönderiminde ağ/5xx hatası: durum bir kez sorulur (site cocukOnayKurtarma)', () async {
      final vm = make();
      stubRequest(const Success(_pendingSms));
      await vm.requestApproval();

      // Yanıt yolda kayboldu, istek aslında onaylandı → akış biter.
      when(() => repo.submitChildApprovalCode('req-1', '111111')).thenAnswer((_) async => const Failure(NetworkException()));
      when(() => repo.childApprovalStatus('req-1')).thenAnswer((_) async => const Success(_approved));
      await vm.submitCode('111111');
      expect(vm.result?.outcome, ChildApprovalOutcome.approved);
      expect(vm.error, isNull);
      verify(() => repo.childApprovalStatus('req-1')).called(1);
      vm.dispose();

      // Hâlâ bekliyorsa ilk hata gösterilir.
      final other = make();
      await other.requestApproval();
      when(() => repo.submitChildApprovalCode('req-1', '222222')).thenAnswer((_) async => const Failure(ServerException(statusCode: 502)));
      when(() => repo.childApprovalStatus('req-1')).thenAnswer((_) async => const Success(_pendingSms));
      await other.submitCode('222222');
      expect(other.result, isNull);
      expect(other.error, isA<ServerException>());
      expect(other.busy, isFalse);

      // Sunucu reddi (4xx) durumu sormaz.
      when(() => repo.submitChildApprovalCode('req-1', '333333')).thenAnswer((_) async => Failure(_problem(ChildApprovalCodes.codeInvalid)));
      await other.submitCode('333333');
      verify(() => repo.childApprovalStatus('req-1')).called(1);
      other.dispose();
    });

    test('kodun süresi dolunca yeni kod hemen istenebilir; yeniden gönderim notu ve sayaç', () async {
      final vm = make();
      stubRequest(const Success(_pendingSms));
      await vm.requestApproval();
      when(() => repo.submitChildApprovalCode(any(), any())).thenAnswer((_) async => Failure(_problem(ChildApprovalCodes.codeExpired)));
      await vm.submitCode('123456');
      expect(vm.codeError?.code, ChildApprovalCodes.codeExpired);
      expect(vm.resendIn(), 0);

      when(() => repo.resendChildApprovalCode('req-1')).thenAnswer((_) async => const Success(ChildApprovalResend(resendSeconds: 30)));
      await vm.resend();
      expect(vm.codeError, isNull);
      expect(vm.note, ChildApprovalNote.codeResent);
      expect(vm.resendIn(), 30);
      vm.dispose();
    });

    test('kod_yok → bekleme adımı ve not; kod adımına dönülebilir', () async {
      final vm = make();
      stubRequest(const Success(_pendingSms));
      await vm.requestApproval();
      when(() => repo.resendChildApprovalCode(any())).thenAnswer((_) async => Failure(_problem(ChildApprovalCodes.noCode)));
      now = now.add(const Duration(minutes: 5));
      await vm.resend();
      expect(vm.step, ChildApprovalStep.waiting);
      expect(vm.note, ChildApprovalNote.noCode);
      vm.enterCode();
      expect(vm.step, ChildApprovalStep.code);
      vm.dispose();
    });

    test('iptal → cancelled; durum yanıtı reddedildi → rejected', () async {
      final vm = make();
      stubRequest(const Success(_pendingSms));
      await vm.requestApproval();
      when(() => repo.cancelChildApproval('req-1')).thenAnswer((_) async => const Success(null));
      await vm.cancel();
      expect(vm.result?.outcome, ChildApprovalOutcome.cancelled);
      vm.dispose();

      final other = make();
      await other.requestApproval();
      when(() => repo.childApprovalStatus('req-1')).thenAnswer(
        (_) async => const Success(ChildApprovalRequest(id: 'req-1', status: ChildApprovalStatus.rejected)),
      );
      await other.checkStatus();
      expect(other.result?.outcome, ChildApprovalOutcome.rejected);
      other.dispose();
    });

    test('akışı bitiren hatalar: seçim süresi doldu, istek kapandı, çocuk zaten bağlı, yeniden giriş', () async {
      Future<ChildApprovalOutcome?> outcomeOf(AppException e) async {
        final vm = make();
        stubRequest(Failure(e));
        await vm.requestApproval();
        final outcome = vm.result?.outcome;
        vm.dispose();
        return outcome;
      }

      expect(await outcomeOf(_problem(ChildApprovalCodes.selectionInvalid)), ChildApprovalOutcome.selectionExpired);
      expect(await outcomeOf(_problem(ChildApprovalCodes.closed)), ChildApprovalOutcome.closed);
      expect(await outcomeOf(_problem(ChildApprovalCodes.notFound)), ChildApprovalOutcome.closed);
      expect(await outcomeOf(_problem(ChildApprovalCodes.alreadyLinked)), ChildApprovalOutcome.alreadyLinked);
      expect(await outcomeOf(_problem('merkezi_kimlik.yeniden_giris')), ChildApprovalOutcome.reconnect);
      expect(await outcomeOf(const UnauthorizedException()), ChildApprovalOutcome.reconnect);
      expect(await outcomeOf(const NetworkException()), isNull);
    });

    test('429 yeniden gönderimi sunucunun süresi kadar kapatır', () async {
      final vm = make();
      stubRequest(const Success(_pendingSms));
      await vm.requestApproval();
      now = now.add(const Duration(minutes: 5));
      when(() => repo.resendChildApprovalCode(any())).thenAnswer(
        (_) async => const Failure(RateLimitException(code: 'cocuk_ekleme.cok_sik', retryAfterSeconds: 45)),
      );
      await vm.resend();
      expect(vm.error, isA<RateLimitException>());
      expect(vm.resendIn(), 45);
      vm.dispose();
    });

    group('bekleme adımında yoklama', () {
      // Her çağrıda yeni ama alanları aynı nesne (modelde değer eşitliği yok).
      ChildApprovalRequest pending() =>
          ChildApprovalRequest(id: 'req-2', status: ChildApprovalStatus.pending, expiresAt: DateTime(2026, 12, 15, 10));
      late ChildApprovalViewModel vm;
      var notified = 0;

      void stubStatus(Future<ApiResult<ChildApprovalRequest>> Function() answer) =>
          when(() => repo.childApprovalStatus('req-2')).thenAnswer((_) => answer());

      setUp(() async {
        vm = make()..select('sec-2');
        stubRequest(Success(pending()));
        await vm.requestApproval();
        notified = 0;
        vm.addListener(() => notified++);
      });

      tearDown(() => vm.dispose());

      test('sessiz soru göstergesiz; durum değişmediyse ya da bağlantı yoksa bildirim yok; onaylanınca biter', () async {
        expect(vm.step, ChildApprovalStep.waiting);
        expect(vm.polling, isTrue);
        stubStatus(() async => Success(pending())); // alanlar aynı: ekran yeniden çizilmez
        final quiet = vm.checkStatus(quiet: true);
        expect(vm.checking, isFalse);
        expect(vm.anyBusy, isFalse);
        await quiet;
        expect(notified, 0);

        stubStatus(() async => const Failure(NetworkException()));
        await vm.checkStatus(quiet: true);
        expect(notified, 0);
        expect(vm.error, isNull);

        stubStatus(() async => const Success(ChildApprovalRequest(id: 'req-2', status: ChildApprovalStatus.approved)));
        await vm.checkStatus(quiet: true);
        expect(notified, 1);
        expect(vm.result?.outcome, ChildApprovalOutcome.approved);
        expect(vm.polling, isFalse);
      });

      test('sessiz soru sürerken "Durumu yenile": gösterge yanar, aynı yanıt elle yenileme olarak işlenir', () async {
        final gate = Completer<ApiResult<ChildApprovalRequest>>();
        stubStatus(() => gate.future);
        final quiet = vm.checkStatus(quiet: true);
        final manual = vm.checkStatus();
        expect(vm.checking, isTrue);
        expect(vm.anyBusy, isTrue);
        expect(notified, 1);
        gate.complete(Success(pending()));
        await Future.wait([quiet, manual]);
        expect(vm.checking, isFalse);
        expect(vm.note, ChildApprovalNote.stillPending);
        verify(() => repo.childApprovalStatus('req-2')).called(1);
      });

      test('kod adımına geçince ve akış bitince yoklama durur', () async {
        // Kod kanalı var ama kod gitmedi → bekleme adımı; "Kodu gir" yoklamayı durdurur.
        stubRequest(const Success(ChildApprovalRequest(id: 'req-3', status: ChildApprovalStatus.pending, codeChannel: 'sms')));
        final sms = make();
        await sms.requestApproval();
        expect(sms.step, ChildApprovalStep.waiting);
        expect(sms.polling, isTrue);
        sms.enterCode();
        expect(sms.polling, isFalse);
        sms.dispose();

        expect(vm.polling, isTrue);
        when(() => repo.cancelChildApproval('req-2')).thenAnswer((_) async => const Success(null));
        await vm.cancel();
        expect(vm.polling, isFalse);
      });
    });
  });

  group('ChildApprovalInboxViewModel', () {
    const item = IncomingChildApproval(id: 'in-1', requesterMaskedName: 'Me*** Ka**', childName: 'Deniz S.');
    const other = IncomingChildApproval(id: 'in-2', childName: 'Can Ö.');

    test('okunamazsa boş (kart gizli)', () async {
      when(() => repo.incomingChildApprovals()).thenAnswer((_) async => const Failure(MaintenanceException()));
      final inbox = ChildApprovalInboxViewModel(repo);
      await inbox.load();
      expect(inbox.items, isEmpty);
      inbox.dispose();
    });

    test('ensureLoaded yalnız bir kez okur', () async {
      when(() => repo.incomingChildApprovals()).thenAnswer((_) async => const Success([item, other]));
      final inbox = ChildApprovalInboxViewModel(repo)
        ..ensureLoaded()
        ..ensureLoaded();
      await Future<void>.delayed(Duration.zero);
      verify(() => repo.incomingChildApprovals()).called(1);
      expect(inbox.items, [item, other]);
      inbox.dispose();
    });

    test('karar: başarıda ve kapanmış istekte satır düşer; başka hatada kalır', () async {
      when(() => repo.incomingChildApprovals()).thenAnswer((_) async => const Success([item, other]));
      final inbox = ChildApprovalInboxViewModel(repo);
      await inbox.load();

      when(() => repo.decideChildApproval('in-1', approve: true)).thenAnswer((_) async => const Success(null));
      expect(await inbox.decide(item, approve: true), isNull);
      expect(inbox.items, [other]);

      when(() => repo.decideChildApproval('in-2', approve: false)).thenAnswer((_) async => const Failure(NetworkException()));
      expect(await inbox.decide(other, approve: false), isA<NetworkException>());
      expect(inbox.items, [other]);

      when(() => repo.decideChildApproval('in-2', approve: false)).thenAnswer(
        (_) async => const Failure(ConflictException(code: ChildApprovalCodes.closed)),
      );
      expect((await inbox.decide(other, approve: false))?.code, ChildApprovalCodes.closed);
      expect(inbox.items, isEmpty);
      inbox.dispose();
    });
  });
}
