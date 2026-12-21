import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_link.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/link/view_model/child_device_link_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'child_link_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeChildLinkRepository repo;
  late DateTime now;
  late ChildDeviceLinkViewModel vm;

  ChildDeviceLinkViewModel make([ChildDeviceLinkMode mode = ChildDeviceLinkMode.code]) =>
      ChildDeviceLinkViewModel(repo, childId: 'c-1', mode: mode, now: () => now);

  setUp(() {
    repo = FakeChildLinkRepository();
    now = DateTime.utc(2026, 12, 21, 10);
    repo.now = () => now;
    vm = make();
  });

  test('metin yüklenir; beyansız kod istenmez', () async {
    await vm.load();
    expect(vm.text, consentV1);
    await vm.requestCode();
    expect(repo.codeCalls, isEmpty);
    expect(vm.issue, ChildDeviceLinkIssue.declarationMissing);
    vm.setDeclared(true);
    expect(vm.issue, isNull);
  });

  test('404 ya da aydinlatma_yok → özellik kapalı', () async {
    repo.texts.add(const Failure(NotFoundException(code: ChildProfileCodes.disclosureMissing)));
    await vm.load();
    expect(vm.unavailable, isTrue);
    final other = make();
    repo.texts.add(const Failure(ValidationException(code: ChildProfileCodes.disclosureMissing)));
    await other.load();
    expect(other.unavailable, isTrue);
  });

  test('ağ hatası: yeniden denenir', () async {
    repo.texts.add(const Failure(NetworkException()));
    await vm.load();
    expect(vm.unavailable, isFalse);
    expect(vm.loadError, isA<NetworkException>());
    await vm.load();
    expect(vm.text, consentV1);
  });

  test('kod: metin kimliğiyle istenir; geri sayım; süre bitince "Yeni kod al" yenisini alır', () async {
    await vm.load();
    vm.setDeclared(true);
    await vm.requestCode();
    expect(repo.codeCalls.single, (childId: 'c-1', consentTextId: 'm-1'));
    expect(vm.code?.code, '482913');
    expect(vm.remaining(), const Duration(minutes: 5));
    now = now.add(const Duration(minutes: 3, seconds: 20));
    expect(vm.remaining(), const Duration(minutes: 1, seconds: 40));
    expect(vm.expired, isFalse);
    now = now.add(const Duration(minutes: 2));
    expect(vm.expired, isTrue);
    expect(vm.remaining(), Duration.zero);

    repo.codes.add(Success(linkCode(now.add(const Duration(minutes: 5)), code: '771204')));
    await vm.requestCode();
    expect(repo.codeCalls, hasLength(2));
    expect(vm.code?.code, '771204');
    expect(vm.expired, isFalse);
  });

  test('beyan_gerekli: metin yeniden okunur, beyan sıfırlanır, güncel kimlikle yeniden gönderilir', () async {
    await vm.load();
    vm.setDeclared(true);
    repo.codes.add(
      const Failure(ValidationException(code: ChildProfileCodes.declarationRequired, extras: {'onayMetniId': 'm-2', 'surum': 2})),
    );
    repo.texts.add(const Success(consentV2));
    await vm.requestCode();
    expect(vm.issue, ChildDeviceLinkIssue.textUpdated);
    expect(vm.text, consentV2);
    expect(vm.declared, isFalse);
    expect(vm.code, isNull);
    vm.setDeclared(true);
    await vm.requestCode();
    expect(repo.codeCalls.last.consentTextId, 'm-2');
    expect(vm.code, isNotNull);
  });

  group('hatalar', () {
    final cases = <AppException, ChildDeviceLinkIssue>{
      const ValidationException(code: ChildProfileCodes.centralAccountRequired): ChildDeviceLinkIssue.centralAccountRequired,
      const ValidationException(code: ChildProfileCodes.adult): ChildDeviceLinkIssue.adult,
      const NotFoundException(code: ChildProfileCodes.notFound): ChildDeviceLinkIssue.notFound,
      const ServerException(statusCode: 500): ChildDeviceLinkIssue.other,
    };
    for (final MapEntry(key: error, value: issue) in cases.entries) {
      test('${error.code ?? error.runtimeType} → $issue', () async {
        await vm.load();
        vm.setDeclared(true);
        repo.codes.add(Failure(error));
        await vm.requestCode();
        expect(vm.issue, issue);
        expect(vm.code, isNull);
      });
    }

    test('kod üretirken aydinlatma_yok → özellik kapalı', () async {
      await vm.load();
      vm.setDeclared(true);
      repo.codes.add(const Failure(ValidationException(code: ChildProfileCodes.disclosureMissing)));
      await vm.requestCode();
      expect(vm.unavailable, isTrue);
    });
  });

  group('ata', () {
    setUp(() => vm = make(ChildDeviceLinkMode.assign));

    test('başarı → assigned; metin kimliği gider', () async {
      await vm.load();
      vm.setDeclared(true);
      await vm.assign();
      expect(repo.assignCalls.single, (childId: 'c-1', consentTextId: 'm-1'));
      expect(vm.assigned, isTrue);
    });

    test('veli_oturumu_gecersiz → yeniden giriş', () async {
      await vm.load();
      vm.setDeclared(true);
      repo.assigns.add(const Failure(ValidationException(code: ChildProfileCodes.parentSessionInvalid)));
      await vm.assign();
      expect(vm.issue, ChildDeviceLinkIssue.parentSessionInvalid);
      expect(vm.assigned, isFalse);
    });

    test('cihaz_siniri → cihaz listesi', () async {
      await vm.load();
      vm.setDeclared(true);
      repo.assigns.add(const Failure(deviceLimitError));
      await vm.assign();
      expect(vm.issue, ChildDeviceLinkIssue.deviceLimit);
      expect(vm.deviceLimit?.devices, hasLength(2));
    });
  });
  group('yoklama (site CocukCihazBaglaDiyalogu)', () {
    test('kod öncesi liste okunamadıysa ilk başarılı yoklama taban olur; süresi dolunca yoklama biter', () async {
      final answers = <ApiResult<List<ChildLinkedDevice>>>[
        const Failure(NetworkException()),
        const Success([ChildLinkedDevice(sessionId: 'o-1')]),
        const Success([ChildLinkedDevice(sessionId: 'o-1'), ChildLinkedDevice(sessionId: 'o-2', deviceName: 'Tablet')]),
      ];
      final p = ChildDeviceLinkViewModel(
        repo,
        childId: 'c-1',
        now: () => now,
        devices: () async => answers.removeAt(0),
        pollEvery: const Duration(hours: 1),
      );
      addTearDown(p.dispose);
      await p.load();
      p.setDeclared(true);
      await p.requestCode();
      expect(p.polling, isTrue);
      await p.checkLinked();
      expect(p.linkedDevice, isNull, reason: 'okunamayan tabana göre eski cihaz "yeni" sayılmaz');
      await p.checkLinked();
      expect(p.linkedDevice?.sessionId, 'o-2');
      expect(p.polling, isFalse);
    });

    test('süresi dolan kodda yoklama durur; cihaz yükleyicisi yoksa hiç başlamaz', () async {
      var reads = 0;
      final p = ChildDeviceLinkViewModel(
        repo,
        childId: 'c-1',
        now: () => now,
        devices: () async {
          reads++;
          return const Success(<ChildLinkedDevice>[]);
        },
        pollEvery: const Duration(hours: 1),
      );
      addTearDown(p.dispose);
      await p.load();
      p.setDeclared(true);
      await p.requestCode();
      now = now.add(const Duration(minutes: 6));
      await p.checkLinked();
      expect(p.polling, isFalse);
      expect(reads, 1, reason: 'süresi dolunca liste okunmaz');

      await vm.load();
      vm.setDeclared(true);
      await vm.requestCode();
      expect(vm.polling, isFalse);
    });
  });
}
