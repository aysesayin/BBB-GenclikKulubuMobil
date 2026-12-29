import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/validators.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_ops.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/children_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

void main() {
  late MockProfileRepository repo;
  late ChildrenViewModel vm;

  const deniz = ChildProfile(id: 'chd-deniz', displayName: 'Deniz S. E.', initial: 'D', age: 9);
  const can = ChildProfile(id: 'chd-can', displayName: 'Can S. E.', initial: 'C', age: 7);

  setUpAll(registerProfileFallbacks);

  var keys = 0;
  AppException? reconnectResult;
  var reconnects = 0;

  setUp(() {
    repo = MockProfileRepository();
    when(() => repo.children()).thenAnswer((_) async => const Success([deniz]));
    when(() => repo.accountOperations()).thenAnswer((_) async => const Success(AccountOps.allOpen));
    keys = 0;
    reconnectResult = null;
    reconnects = 0;
    vm = ChildrenViewModel(
      repo,
      clock: () => DateTime(2026, 10, 16),
      keyFactory: () => 'k${++keys}',
      reconnect: () async {
        reconnects++;
        return reconnectResult;
      },
    );
  });

  test('çocuğun ekranından dönünce liste sessizce yenilenir; okunamazsa eldeki liste kalır', () async {
    await vm.load();
    final seen = <Type>[];
    vm.addListener(() => seen.add(vm.state.runtimeType));
    final yeni = deniz.copyWith(avatarUrl: 'https://hesap.test/c.webp');
    when(() => repo.children()).thenAnswer((_) async => Success([yeni]));
    await vm.reloadQuietly();
    expect((vm.state as ViewSuccess<List<ChildProfile>>).data, [yeni]);
    expect(seen, hasLength(1), reason: 'yükleme durumu yayılmaz');

    when(() => repo.children()).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.reloadQuietly();
    expect((vm.state as ViewSuccess<List<ChildProfile>>).data, [yeni]);
  });

  void stubOps(AccountOps ops) => when(() => repo.accountOperations()).thenAnswer((_) async => Success(ops));

  void stubRemove(ApiResult<List<ChildProfile>> r) => when(
    () => repo.removeChild(
      id: any(named: 'id'),
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).thenAnswer((_) async => r);

  List<String> removeKeys() => verify(
    () => repo.removeChild(
      id: any(named: 'id'),
      idempotencyKey: captureAny(named: 'idempotencyKey'),
    ),
  ).captured.cast<String>();

  List<ChildProfile> kids() => (vm.state as ViewSuccess<List<ChildProfile>>).data;

  void stubAdd(ApiResult<ChildAddResult> r) => when(
    () => repo.addChild(
      tckn: any(named: 'tckn'),
      birthDate: any(named: 'birthDate'),
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).thenAnswer((_) async => r);

  List<String> sentKeys() => verify(
    () => repo.addChild(
      tckn: any(named: 'tckn'),
      birthDate: any(named: 'birthDate'),
      idempotencyKey: captureAny(named: 'idempotencyKey'),
    ),
  ).captured.cast<String>();

  Future<ChildAddResult?> submit() => vm.add(tckn: validTckn, birthDate: '10.03.2019');

  test('eşitleme: başarıda liste yenilenir; hatada liste korunur ve hata döner', () async {
    await vm.load();
    when(() => repo.refreshChildren()).thenAnswer((_) async => const Success([deniz, can]));
    expect(await vm.sync(), isNull);
    expect(kids(), [deniz, can]);

    const relogin = ValidationException(code: 'merkezi_kimlik.yeniden_giris');
    when(() => repo.refreshChildren()).thenAnswer((_) async => const Failure(relogin));
    expect(await vm.sync(), relogin);
    expect(kids(), [deniz, can]);
    expect(ChildrenViewModel.needsReconnect(relogin), isTrue);
    expect(ChildrenViewModel.needsReconnect(const UnauthorizedException(code: 'oturum.gecersiz')), isTrue);
    expect(ChildrenViewModel.needsReconnect(const ValidationException(code: 'cocuk_kaldirma.scope_yetersiz')), isTrue);
    expect(ChildrenViewModel.needsReconnect(const NetworkException()), isFalse);
  });

  test('tarih ayrıştırma', () {
    expect(ChildrenViewModel.parseDate('02.05.2017'), DateTime(2017, 5, 2));
    expect(ChildrenViewModel.parseDate('31.02.2017'), isNull);
    expect(ChildrenViewModel.parseDate('2017-05-02'), isNull);
  });

  test('geçersiz TCKN ve tarih istemcide yakalanır', () async {
    await vm.load();
    expect(await vm.add(tckn: '123 456 780 12', birthDate: '99.99.2000'), isNull);
    expect(vm.tcknIssue, ValidationIssue.tcknInvalid);
    expect(vm.dateInvalid, isTrue);
    verifyNever(
      () => repo.addChild(
        tckn: any(named: 'tckn'),
        birthDate: any(named: 'birthDate'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    );
  });

  test('veli beyanı işaretlenmeden istek gitmez; işaretleyince hata kalkar', () async {
    await vm.load();
    expect(vm.canAdd, isTrue);
    await submit();
    expect(vm.declarationMissing, isTrue);
    verifyNever(
      () => repo.addChild(
        tckn: any(named: 'tckn'),
        birthDate: any(named: 'birthDate'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    );
    vm.setDeclared(true);
    expect(vm.declarationMissing, isFalse);
  });

  test('işlem durumları: açık / yeniden bağlan / yakında; okunamazsa hepsi yakında', () async {
    await vm.load();
    expect((vm.addState, vm.removeState, vm.canAdd), (AccountOpState.open, AccountOpState.open, true));
    stubOps(const AccountOps(childAdd: AccountOpState.reconnect));
    await vm.load();
    expect((vm.addState, vm.removeState, vm.canAdd), (AccountOpState.reconnect, AccountOpState.soon, false));
    when(() => repo.accountOperations()).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    expect((vm.addState, vm.removeState), (AccountOpState.soon, AccountOpState.soon));
    // Kapalıyken gönderim yapılmaz.
    vm.setDeclared(true);
    expect(await submit(), isNull);
    verifyNever(
      () => repo.addChild(
        tckn: any(named: 'tckn'),
        birthDate: any(named: 'birthDate'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    );
  });

  test('yeniden bağlan: başarıda durumlar ve liste yeniden okunur; pencere kapatılırsa sessiz; hata döner', () async {
    stubOps(const AccountOps(childAdd: AccountOpState.reconnect, childRemove: AccountOpState.reconnect));
    await vm.load();
    stubOps(AccountOps.allOpen);
    when(() => repo.children()).thenAnswer((_) async => const Success([deniz, can]));
    expect(await vm.reconnect(), isNull);
    expect(reconnects, 1);
    expect((vm.addState, vm.removeState), (AccountOpState.open, AccountOpState.open));
    expect(kids(), [deniz, can]);
    expect(vm.reconnecting, isFalse);

    reconnectResult = const CancelledException();
    expect(await vm.reconnect(), isNull);
    reconnectResult = const NetworkException();
    expect(await vm.reconnect(), isA<NetworkException>());
    verify(() => repo.accountOperations()).called(2);
  });

  test('18 yaşını doldurmuş kişi istemcide reddedilir', () async {
    await vm.load();
    expect(await vm.add(tckn: validTckn, birthDate: '02.05.2007'), isNull);
    expect(vm.issue, ChildFormIssue.overAge);
  });

  test('gelecek tarih reddedilir', () async {
    await vm.load();
    await vm.add(tckn: validTckn, birthDate: '01.01.2030');
    expect(vm.dateFuture, isTrue);
  });

  test('başarılı ekleme: rakamlar gönderilir, liste güncellenir, beyan sıfırlanır', () async {
    stubAdd(const Success(ChildAddResult(added: can)));
    await vm.load();
    vm.setDeclared(true);
    final r = await vm.add(tckn: '100 000 001 46', birthDate: '10.03.2019');
    expect(r!.added, can);
    verify(() => repo.addChild(tckn: validTckn, birthDate: DateTime(2019, 3, 10), idempotencyKey: 'k1')).called(1);
    expect(kids().map((c) => c.id), ['chd-deniz', 'chd-can']);
    expect(vm.submitting, isFalse);
    expect(vm.declared, isFalse);
  });

  test('canlı: sunucunun döndürdüğü liste ekrandakinin yerine geçer; eklenen bilinmeyebilir', () async {
    stubAdd(const Success(ChildAddResult(children: [can])));
    await vm.load();
    vm.setDeclared(true);
    final r = await submit();
    expect(r, isNotNull);
    expect(r!.added, isNull);
    expect(kids(), [can]);
  });

  test('anahtar: ağ hatasından sonra aynı gönderimde korunur; girdi değişince ya da başka hatada yenilenir', () async {
    await vm.load();
    vm.setDeclared(true);
    stubAdd(const Failure(NetworkException()));
    await submit();
    await submit();
    expect(sentKeys(), ['k1', 'k1']);

    vm.clearIssues();
    stubAdd(const Failure(ConflictException(code: 'cocuk_ekleme.veli_siniri')));
    await submit();
    await submit();
    expect(sentKeys(), ['k2', 'k3']);
  });

  test('canlı hata kodları forma eşlenir', () async {
    await vm.load();
    vm.setDeclared(true);
    Future<void> failWith(AppException e) async {
      stubAdd(Failure(e));
      await submit();
    }

    await failWith(const ValidationException(code: 'cocuk_ekleme.tc_gecersiz'));
    expect(vm.tcknIssue, ValidationIssue.tcknInvalid);
    await failWith(const ValidationException(code: 'cocuk_ekleme.dogum_tarihi_gecersiz'));
    expect(vm.dateInvalid, isTrue);
    await failWith(const ValidationException(code: 'cocuk_ekleme.beyan_gerekli'));
    expect(vm.declarationMissing, isTrue);
    vm.setDeclared(true);
    await failWith(const ValidationException(code: 'cocuk_ekleme.resit'));
    expect(vm.issue, ChildFormIssue.overAge);
    await failWith(const ValidationException(code: 'cocuk_ekleme.kimlik_dogrulanamadi'));
    expect(vm.issue, ChildFormIssue.mernisFailed);
    await failWith(const ForbiddenException(code: 'cocuk_ekleme.guvence_yetersiz'));
    expect(vm.issue, isNull);
    expect(vm.error?.code, 'cocuk_ekleme.guvence_yetersiz');
    await failWith(const RateLimitException(code: 'cocuk_ekleme.cok_sik', retryAfterSeconds: 30));
    expect((vm.error! as RateLimitException).retryAfterSeconds, 30);
    await failWith(const ValidationException(code: 'cocuk_ekleme.eklenemedi'));
    expect(vm.error?.code, 'cocuk_ekleme.eklenemedi');
    expect(vm.addState, AccountOpState.open, reason: 'eklenemedi satır içi hata; kart açık kalır');
    await failWith(const ValidationException(code: 'cocuk_ekleme.scope_yetersiz'));
    expect(vm.addState, AccountOpState.reconnect);
    vm.clearIssues();
    expect(vm.addState, AccountOpState.reconnect, reason: 'girdi değişmesi yeniden giriş gereğini kaldırmaz');
  });

  test('401 ve merkezi_kimlik.yeniden_giris de yeniden bağlan durumuna geçirir', () async {
    for (final e in const <AppException>[UnauthorizedException(), ValidationException(code: 'merkezi_kimlik.yeniden_giris')]) {
      await vm.load();
      vm.setDeclared(true);
      stubAdd(Failure(e));
      await submit();
      expect(vm.addState, AccountOpState.reconnect);
    }
  });

  test('zaten bağlı: uyarı + liste sessizce yeniden okunur', () async {
    await vm.load();
    vm.setDeclared(true);
    when(() => repo.children()).thenAnswer((_) async => const Success([deniz, can]));
    stubAdd(const Failure(ConflictException(code: 'cocuk_ekleme.zaten_bagli')));
    await submit();
    await pumpEventQueue();
    expect(vm.issue, ChildFormIssue.alreadyAdded);
    expect(kids(), [deniz, can]);
  });

  test('sunucuda kapalı / yapılandırma hatası: kart "yakında" olur', () async {
    for (final code in ['cocuk_ekleme.kapali', 'cocuk_ekleme.yapilandirma_hatasi']) {
      await vm.load();
      vm.setDeclared(true);
      stubAdd(Failure(MaintenanceException(code: code)));
      await submit();
      expect(vm.addState, AccountOpState.soon);
      expect(vm.canAdd, isFalse);
    }
  });

  test('mock (kodsuz): yaş reddi (403) → overAge, MERNİS uyuşmazlığı (422) → mernisFailed', () async {
    await vm.load();
    vm.setDeclared(true);
    stubAdd(const Failure(ForbiddenException()));
    await vm.add(tckn: validTckn, birthDate: '10.03.2019');
    expect(vm.issue, ChildFormIssue.overAge);
    stubAdd(const Failure(ValidationException()));
    await vm.add(tckn: validTckn, birthDate: '10.03.2019');
    expect(vm.issue, ChildFormIssue.mernisFailed);
    stubAdd(const Failure(ConflictException()));
    await vm.add(tckn: validTckn, birthDate: '10.03.2019');
    expect(vm.issue, ChildFormIssue.alreadyAdded);
  });

  test('ağ hatası genel hata olarak saklanır; clearIssues temizler', () async {
    await vm.load();
    vm.setDeclared(true);
    stubAdd(const Failure(NetworkException()));
    await vm.add(tckn: validTckn, birthDate: '10.03.2019');
    expect(vm.issue, isNull);
    expect(vm.error, isA<NetworkException>());
    vm.clearIssues();
    expect(vm.error, isNull);
  });

  group('kaldırma', () {
    test('başarı: sunucunun listesi ekrana gelir', () async {
      when(() => repo.children()).thenAnswer((_) async => const Success([deniz, can]));
      await vm.load();
      stubRemove(const Success([deniz]));
      expect(await vm.remove(can), isNull);
      verify(() => repo.removeChild(id: 'chd-can', idempotencyKey: 'k1')).called(1);
      expect(kids(), [deniz]);
      expect(vm.removingId, isNull);
    });

    test('409 açık kayıt: hata döner, liste ve durum değişmez', () async {
      await vm.load();
      stubRemove(const Failure(ConflictException(code: 'cocuk_kaldirma.acik_kayit_var')));
      final e = await vm.remove(deniz);
      expect(e?.code, 'cocuk_kaldirma.acik_kayit_var');
      expect(kids(), [deniz]);
      expect(vm.removeState, AccountOpState.open);
    });

    test('scope yetersiz: yeniden bağlan durumuna geçer, sonraki deneme istek göndermez', () async {
      await vm.load();
      stubRemove(const Failure(ValidationException(code: 'cocuk_kaldirma.scope_yetersiz')));
      expect(ChildrenViewModel.needsReconnect((await vm.remove(deniz))!), isTrue);
      expect(vm.removeState, AccountOpState.reconnect);
      expect(await vm.remove(deniz), isA<CancelledException>());
      verify(
        () => repo.removeChild(
          id: any(named: 'id'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
    });

    test('kapalı: yakında olur', () async {
      await vm.load();
      stubRemove(const Failure(MaintenanceException(code: 'cocuk_kaldirma.kapali')));
      await vm.remove(deniz);
      expect(vm.removeState, AccountOpState.soon);
    });

    test('anahtar: yalnız ağ hatasından sonra aynı çocuk için korunur', () async {
      when(() => repo.children()).thenAnswer((_) async => const Success([deniz, can]));
      await vm.load();
      stubRemove(const Failure(NetworkException()));
      await vm.remove(deniz);
      await vm.remove(deniz);
      await vm.remove(can);
      expect(removeKeys(), ['k1', 'k1', 'k2']);

      stubRemove(const Failure(RateLimitException(code: 'cocuk_kaldirma.cok_sik')));
      await vm.remove(can);
      await vm.remove(can);
      expect(removeKeys(), ['k2', 'k3']);
    });
  });
}
