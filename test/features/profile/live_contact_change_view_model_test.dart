import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/validators.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/contact_change.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/contact_change_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/settings/view_model/live_contact_flow.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/settings/view_model/live_email_change_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/settings/view_model/live_phone_change_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements ContactChangeRepository {}

const _phoneStart = PhoneChangeStart(
  oldRequestId: 'e1',
  newRequestId: 'y1',
  oldMasked: '0555***11',
  newMasked: '0532***22',
  resendSeconds: 60,
);
const _emailStart = EmailChangeStart(requestId: 't1', channel: EmailCodeChannel.sms, maskedPhone: '0555***11', resendSeconds: 30);
const _pending = EmailChangePending(masked: 'a***@x.com', remainingTries: 5);

ValidationException _v(String reason) => ValidationException(code: 'profil_degisim.$reason');

void main() {
  late _MockRepo repo;
  late DateTime now;
  late int keys;
  late List<AppException?> reconnects;

  setUpAll(() => registerFallbackValue(_phoneStart));

  setUp(() {
    repo = _MockRepo();
    now = DateTime(2026, 12, 10, 12);
    keys = 0;
    reconnects = [];
  });

  Future<AppException?> reconnect() async => reconnects.isEmpty ? null : reconnects.removeAt(0);
  String key() => 'anahtar-${++keys}';

  group('telefon', () {
    LivePhoneChangeViewModel vm0() => LivePhoneChangeViewModel(repo, reconnect: reconnect, keyFactory: key, now: () => now);

    void stubStart(ApiResult<PhoneChangeStart> r) => when(() => repo.startPhone(any(), key: any(named: 'key'))).thenAnswer((_) async => r);
    void stubComplete(ApiResult<void> r) => when(
      () => repo.completePhone(
        newPhone: any(named: 'newPhone'),
        start: any(named: 'start'),
        oldCode: any(named: 'oldCode'),
        newCode: any(named: 'newCode'),
        totp: any(named: 'totp'),
        key: any(named: 'key'),
      ),
    ).thenAnswer((_) async => r);

    test('başarı: numara → iki kod → değişti; numara normalize edilir', () async {
      stubStart(const Success(_phoneStart));
      stubComplete(const Success(null));
      final vm = vm0();
      expect(await vm.sendCode('532 111 22 33'), isTrue);
      verify(() => repo.startPhone('05321112233', key: 'anahtar-1')).called(1);
      expect(vm.step, PhoneChangeStep.codes);
      expect(vm.resendIn(), 60);
      expect(await vm.complete(oldCode: '1234', newCode: '5678'), isTrue);
      verify(
        () => repo.completePhone(newPhone: '05321112233', start: _phoneStart, oldCode: '1234', newCode: '5678', totp: null, key: 'anahtar-2'),
      ).called(1);
    });

    test('geçersiz numara ve eksik kod yerelde yakalanır', () async {
      final vm = vm0();
      expect(await vm.sendCode('123'), isFalse);
      expect(vm.issueOf(ContactField.phone), ValidationIssue.phoneInvalid);
      verifyNever(() => repo.startPhone(any(), key: any(named: 'key')));
    });

    test('yanlış kod: genel hata, ikinci denemede yeni key; totp_gerekli TOTP alanını açar', () async {
      stubStart(const Success(_phoneStart));
      final vm = vm0();
      await vm.sendCode('05321112233');
      stubComplete(Failure(_v('kod_gecersiz')));
      expect(await vm.complete(oldCode: '1234', newCode: '5678'), isFalse);
      expect(vm.error?.code, 'profil_degisim.kod_gecersiz');
      expect(vm.errorFields, isEmpty);
      stubComplete(const Failure(ForbiddenException(code: 'profil_degisim.totp_gerekli')));
      await vm.complete(oldCode: '1234', newCode: '5679');
      expect(vm.totpRequired, isTrue);
      expect(vm.errorFields, {ContactField.totp});
      // TOTP zorunlu olunca boş TOTP gönderilmez.
      expect(await vm.complete(oldCode: '1234', newCode: '5679'), isFalse);
      expect(vm.issueOf(ContactField.totp), isNotNull);
    });

    test('ağ hatasında aynı gövde aynı key ile tekrarlanır', () async {
      stubStart(const Failure(NetworkException()));
      final vm = vm0();
      await vm.sendCode('05321112233');
      await vm.sendCode('05321112233');
      verify(() => repo.startPhone('05321112233', key: 'anahtar-1')).called(2);
    });

    test('çok sık: hata ve süre dolmadan yeniden gönderilmez', () async {
      stubStart(const Success(_phoneStart));
      final vm = vm0();
      await vm.sendCode('05321112233');
      expect(await vm.resend(), isFalse);
      now = now.add(const Duration(seconds: 61));
      stubStart(const Failure(RateLimitException(code: 'profil_degisim.cok_sik', retryAfterSeconds: 30)));
      expect(await vm.resend(), isFalse);
      expect(vm.error, isA<RateLimitException>());
      expect(vm.block, isNull);
    });

    test('hataliKodlar: yalnız eski kod ya da ikisi alanların altında; kalanDeneme okunur', () async {
      stubStart(const Success(_phoneStart));
      final vm = vm0();
      await vm.sendCode('05321112233');
      stubComplete(
        const Failure(ValidationException(code: 'profil_degisim.kod_gecersiz', extras: {'hataliKodlar': ['eski'], 'kalanDeneme': 2})),
      );
      await vm.complete(oldCode: '1234', newCode: '5678');
      expect(vm.errorFields, {ContactField.oldCode});
      expect(ContactChangeCodes.remainingTries(vm.error!), 2);
      stubComplete(
        const Failure(ValidationException(code: 'profil_degisim.kod_gecersiz', extras: {'hataliKodlar': ['eski', 'yeni'], 'kalanDeneme': '1'})),
      );
      await vm.complete(oldCode: '1234', newCode: '5679');
      expect(vm.errorFields, {ContactField.oldCode, ContactField.newCode});
      expect(ContactChangeCodes.remainingTries(vm.error!), 1);
    });

    test('beklemede: beklemeBitis tarihi okunur; yoksa ya da bozuksa null', () async {
      stubStart(const Failure(ForbiddenException(code: 'profil_degisim.beklemede', extras: {'beklemeBitis': '2026-12-12T09:30:00Z'})));
      final vm = vm0();
      await vm.sendCode('05321112233');
      expect(vm.block, isNull);
      expect(vm.errorFields, isEmpty);
      expect(ContactChangeCodes.waitUntil(vm.error!), DateTime.utc(2026, 12, 12, 9, 30).toLocal());
      stubStart(const Failure(ForbiddenException(code: 'profil_degisim.beklemede', extras: {'beklemeBitis': 'yarın'})));
      await vm.sendCode('05321112234');
      expect(ContactChangeCodes.waitUntil(vm.error!), isNull);
      stubStart(const Failure(ForbiddenException(code: 'profil_degisim.beklemede')));
      await vm.sendCode('05321112235');
      expect(ContactChangeCodes.waitUntil(vm.error!), isNull);
    });

    test('scope_yetersiz → yeniden giriş; başarıda engel kalkar, iptalde kalır', () async {
      stubStart(Failure(_v('scope_yetersiz')));
      final vm = vm0();
      await vm.sendCode('05321112233');
      expect(vm.block, ContactBlock.reconnect);
      reconnects.add(const CancelledException());
      expect(await vm.reconnect(), isFalse);
      expect(vm.block, ContactBlock.reconnect);
      expect(await vm.reconnect(), isTrue);
      expect(vm.block, isNull);
    });

    test('kapali → yakında; 401 (oturum süresi) yeniden giriş istemez', () async {
      stubStart(const Failure(MaintenanceException(code: 'profil_degisim.kapali')));
      final vm = vm0();
      await vm.sendCode('05321112233');
      expect(vm.block, ContactBlock.closed);

      stubStart(const Failure(UnauthorizedException(code: 'oturum.gecersiz')));
      final other = vm0();
      await other.sendCode('05321112233');
      expect(other.block, isNull);
      expect(other.error, isA<UnauthorizedException>());
    });
  });

  group('e-posta', () {
    LiveEmailChangeViewModel vm0() => LiveEmailChangeViewModel(repo, reconnect: reconnect, keyFactory: key, now: () => now);

    void stubSubmit(ApiResult<EmailChangePending> r) => when(
      () => repo.submitEmail(
        requestId: any(named: 'requestId'),
        code: any(named: 'code'),
        newEmail: any(named: 'newEmail'),
        totp: any(named: 'totp'),
        key: any(named: 'key'),
      ),
    ).thenAnswer((_) async => r);

    setUp(() => when(() => repo.startEmail(key: any(named: 'key'))).thenAnswer((_) async => const Success(_emailStart)));

    test('başarı: kod → kod + adres → adres kodu', () async {
      stubSubmit(const Success(_pending));
      when(() => repo.verifyEmail(any(), key: any(named: 'key'))).thenAnswer((_) async => const Success(null));
      final vm = vm0();
      expect(await vm.sendCode(), isTrue);
      expect((vm.step, vm.start?.target), (EmailChangeStep.code, '0555***11'));
      expect(await vm.submit(code: '123456', email: ' a@x.com '), isTrue);
      verify(() => repo.submitEmail(requestId: 't1', code: '123456', newEmail: 'a@x.com', totp: null, key: 'anahtar-2')).called(1);
      expect((vm.step, vm.pending?.remainingTries), (EmailChangeStep.address, 5));
      expect(await vm.verify('654321'), isTrue);
    });

    test('yanlış kod koda, adres hatası adres alanına yazılır', () async {
      final vm = vm0();
      await vm.sendCode();
      stubSubmit(Failure(_v('kod_gecersiz')));
      await vm.submit(code: '123456', email: 'a@x.com');
      expect(vm.errorFields, {ContactField.code});
      stubSubmit(const Failure(ConflictException(code: 'profil_degisim.eposta_baska_hesapta')));
      await vm.submit(code: '123456', email: 'b@x.com');
      expect(vm.errorFields, {ContactField.email});
      expect(vm.step, EmailChangeStep.code);
    });

    test('e-posta: yanlış kodun kalanDeneme eki okunur', () async {
      final vm = vm0();
      await vm.sendCode();
      stubSubmit(const Failure(ValidationException(code: 'profil_degisim.kod_gecersiz', extras: {'kalanDeneme': 3})));
      await vm.submit(code: '123456', email: 'a@x.com');
      expect(ContactChangeCodes.remainingTries(vm.error!), 3);
    });

    test('adres kodunun süresi dolunca baştan başlanır, hata kalır', () async {
      stubSubmit(const Success(_pending));
      when(() => repo.verifyEmail(any(), key: any(named: 'key'))).thenAnswer((_) async => Failure(_v('kod_suresi_doldu')));
      final vm = vm0();
      await vm.sendCode();
      await vm.submit(code: '123456', email: 'a@x.com');
      expect(await vm.verify('654321'), isFalse);
      expect(vm.step, EmailChangeStep.start);
      expect(vm.error?.code, 'profil_degisim.kod_suresi_doldu');
    });

    test('bekleyen değişiklik iptal edilir', () async {
      stubSubmit(const Success(_pending));
      when(() => repo.cancelEmail()).thenAnswer((_) async => const Success(null));
      final vm = vm0();
      await vm.sendCode();
      await vm.submit(code: '123456', email: 'a@x.com');
      expect(await vm.cancel(), isTrue);
      expect(vm.step, EmailChangeStep.start);
      expect(vm.pending, isNull);
    });

    test('merkezi_kimlik.yeniden_giris → yeniden giriş; kapali → yakında', () async {
      when(() => repo.startEmail(key: any(named: 'key'))).thenAnswer((_) async => const Failure(ValidationException(code: 'merkezi_kimlik.yeniden_giris')));
      final vm = vm0();
      await vm.sendCode();
      expect(vm.block, ContactBlock.reconnect);
      when(() => repo.startEmail(key: any(named: 'key'))).thenAnswer((_) async => const Failure(MaintenanceException(code: 'profil_degisim.kapali')));
      final other = vm0();
      await other.sendCode();
      expect(other.block, ContactBlock.closed);
    });
  });
}
