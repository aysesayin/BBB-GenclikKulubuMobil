import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/child_detail_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/child_sign_out_requests_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'child_management_fakes.dart';

void main() {
  late FakeChildManagementRepository repo;
  ChildDetailViewModel vm() => ChildDetailViewModel(repo, childId: 'c-1', now: () => testNow);

  setUp(() => repo = FakeChildManagementRepository());

  group('özet (tek kaynak, sitedeki gibi)', () {
    test('load: yalnız ozet okunur; cihazlar, sınır, erişim ondan', () async {
      final m = vm();
      expect(m.loading, isTrue);
      await m.load();
      expect((repo.summaryCalls, repo.deviceCalls, repo.accessCalls), (1, 0, 0));
      expect(m.summary!.name, 'Deniz');
      expect((m.devices.length, m.deviceLimit, m.pinSet, m.limitReached), (2, 3, false, false));
      expect(m.access!.of(ChildPermission.gift)!.institutionAllows, isFalse);
    });

    test('sınır dolu: limitReached', () async {
      repo.summaries.add(Success(testSummary().copyWith(devices: [freshDevice, staleDevice, freshDevice])));
      final m = vm();
      await m.load();
      expect(m.limitReached, isTrue);
    });

    test('hata: error; yeniden okununca temizlenir', () async {
      repo.summaries.add(const Failure(ServerException()));
      final m = vm();
      await m.load();
      expect((m.loading, m.summary), (false, null));
      expect(m.error, isA<ServerException>());
      await m.load();
      expect((m.summary?.name, m.error), ('Deniz', null));
    });

    test('404 bulunamadi: notFound (ekran geri döner, liste tazelenir)', () async {
      repo.summaries.add(const Failure(notFoundError));
      final m = vm();
      await m.load();
      expect(m.notFound, isTrue);
    });

    test('veli_gerekli (veli için beklenmez): genel hata, notFound değil', () async {
      repo.summaries.add(const Failure(ForbiddenException(code: ChildProfileCodes.parentRequired)));
      final m = vm();
      await m.load();
      expect(m.error, isA<ForbiddenException>());
      expect(m.notFound, isFalse);
    });
  });

  group('cihaz kaldır', () {
    test('başarı: hemen listeden düşer, özet yeniden okunur', () async {
      final m = vm();
      await m.load();
      repo.summaries.add(Success(testSummary().copyWith(devices: [freshDevice])));
      expect(await m.removeDevice('o-2'), isNull);
      expect(repo.removeCalls, ['o-2']);
      expect(m.devices.map((d) => d.sessionId), ['o-1']);
      expect(repo.summaryCalls, 2);
      expect(m.removingId, isNull);
    });

    test('hata: liste değişmez, hata döner; bulunamadi → notFound', () async {
      repo.removals
        ..add(const Failure(ServerException()))
        ..add(const Failure(notFoundError));
      final m = vm();
      await m.load();
      expect(await m.removeDevice('o-2'), isA<ServerException>());
      expect(m.devices, hasLength(2));
      expect(m.notFound, isFalse);
      await m.removeDevice('o-2');
      expect(m.notFound, isTrue);
    });
  });

  group('izinler', () {
    test('iyimser: anahtar hemen döner, yalnız değişen izin gider; istek sürerken başka izin gönderilmez', () async {
      final m = vm();
      await m.load();
      repo.updateGate = Completer<void>();
      final done = m.setPermission(ChildPermission.game, false);
      expect(m.access!.of(ChildPermission.game)!.enabled, isFalse, reason: 'iyimser');
      expect(m.savingPermission, ChildPermission.game);
      expect(await m.setPermission(ChildPermission.buan, false), isNull);
      expect(repo.updateCalls, [
        {ChildPermission.game: false},
      ]);
      repo.updateGate!.complete();
      expect(await done, isNull);
      expect(m.access!.of(ChildPermission.game)!.enabled, isFalse);
      expect(m.savingPermission, isNull);
    });

    test('hata: eski hâline döner, hata döner', () async {
      repo.updates.add(const Failure(ValidationException(code: ChildProfileCodes.permissionInvalid)));
      final m = vm();
      await m.load();
      final error = await m.setPermission(ChildPermission.opportunity, true);
      expect(error?.code, ChildProfileCodes.permissionInvalid);
      final s = m.access!.of(ChildPermission.opportunity)!;
      expect((s.enabled, s.parentSetting), (false, false));
    });

    test('kurumun kapattığı izin gönderilmez', () async {
      final m = vm();
      await m.load();
      expect(await m.setPermission(ChildPermission.gift, true), isNull);
      expect(repo.updateCalls, isEmpty);
    });

    test('404 bulunamadi: geri alınır ve notFound', () async {
      repo.updates.add(const Failure(notFoundError));
      final m = vm();
      await m.load();
      await m.setPermission(ChildPermission.game, false);
      expect(m.access!.of(ChildPermission.game)!.enabled, isTrue);
      expect(m.notFound, isTrue);
    });
  });

  group('PIN', () {
    test('ön denetim (sitedeki pinSorunu): uzunluk, aynı, ardışık, eşleşme; istek gitmez', () async {
      final m = vm();
      await m.load();
      expect(await m.setPin('123', '123'), ChildPinIssue.length);
      expect(await m.setPin('1234567', '1234567'), ChildPinIssue.length);
      expect(await m.setPin('12a4', '12a4'), ChildPinIssue.length);
      expect(await m.setPin('1111', '1111'), ChildPinIssue.same);
      expect(await m.setPin('1234', '1234'), ChildPinIssue.sequential);
      expect(await m.setPin('654321', '654321'), ChildPinIssue.sequential);
      expect(await m.setPin('2580', '2581'), ChildPinIssue.mismatch);
      expect(repo.pinCalls, isEmpty);
      expect(childPinIssue('1357'), isNull);
    });

    test('başarı: PIN tanımlı olur, özet yeniden okunur', () async {
      final m = vm();
      await m.load();
      expect(m.pinSet, isFalse);
      expect(await m.setPin('2580', '2580'), isNull);
      expect(repo.pinCalls, ['2580']);
      expect(m.pinSet, isTrue);
      expect(repo.summaryCalls, 2);
    });

    test('pin_gecersiz: weak; başka hata: other + pinError', () async {
      repo.pins
        ..add(const Failure(ValidationException(code: ChildProfileCodes.pinInvalid)))
        ..add(const Failure(ServerException()));
      final m = vm();
      await m.load();
      expect(await m.setPin('2580', '2580'), ChildPinIssue.weak);
      expect(m.pinSet, isFalse);
      expect(await m.setPin('2580', '2580'), ChildPinIssue.other);
      expect(m.pinError, isA<ServerException>());
    });
  });

  group('çıkış istekleri kartı', () {
    ChildSignOutRequestsViewModel requests({List<({String id, String name})>? children}) =>
        ChildSignOutRequestsViewModel(repo, children: children ?? [(id: 'c-1', name: 'Deniz')]);

    test('bütün çocukların istekleri; okunamayan çocuk sessizce atlanır', () async {
      repo.requestLists
        ..add(Success([pendingRequest()]))
        ..add(const Failure(NetworkException()));
      final m = requests(children: [(id: 'c-1', name: 'Deniz'), (id: 'c-2', name: 'Ela')]);
      await m.load();
      expect(m.rows.single.childName, 'Deniz');
      expect(m.rows.single.request.code, '482913');
    });

    test('onayla: satır düşer', () async {
      final m = requests();
      await m.load();
      expect(await m.approve(m.rows.single), isNull);
      expect(repo.approveCalls, ['i-1']);
      expect(m.rows, isEmpty);
    });

    test('istek artık yok (cikis_istegi_yok): hata döner, liste yeniden okunur', () async {
      repo.approvals.add(const Failure(NotFoundException(code: ChildProfileCodes.logoutRequestMissing)));
      final m = requests();
      await m.load();
      repo.requestsNow = [];
      final error = await m.approve(m.rows.single);
      expect(error?.code, ChildProfileCodes.logoutRequestMissing);
      expect(m.rows, isEmpty);
      expect(repo.requestCalls, 2);
    });

    test('yoklama: load yeni istekleri getirir; çocuk listesi değişince yeniden okunur, aynıysa okunmaz', () async {
      repo.requestsNow = [];
      final m = requests();
      await m.load();
      expect(m.rows, isEmpty);
      repo.requestsNow = [pendingRequest(id: 'i-9')];
      await m.load();
      expect(m.rows.single.request.id, 'i-9');
      final calls = repo.requestCalls;
      m.setChildren([(id: 'c-1', name: 'Deniz')]);
      expect(repo.requestCalls, calls);
      m.setChildren([(id: 'c-1', name: 'Deniz'), (id: 'c-2', name: 'Ela')]);
      await Future<void>.delayed(Duration.zero);
      expect(repo.requestCalls, calls + 2);
    });
  });
}
