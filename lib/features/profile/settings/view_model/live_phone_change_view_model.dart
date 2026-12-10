import '../../../../core/network/api_result.dart';
import '../../../../core/utils/validators.dart';
import '../../../../data/models/profile/account_settings.dart';
import '../../../../data/models/profile/contact_change.dart';
import '../../../../data/repositories/contact_change_repository.dart';
import 'contact_change_view_model.dart';
import 'live_contact_flow.dart';

enum PhoneChangeStep { number, codes }

/// Canlı telefon değişimi: 1) yeni numara → şu anki ve yeni numaraya kod, 2) iki kod (+ TOTP'li hesapta doğrulama
/// uygulaması kodu) → değişir.
class LivePhoneChangeViewModel extends LiveContactFlow {
  LivePhoneChangeViewModel(this._repo, {required super.reconnect, super.keyFactory, super.now});

  final ContactChangeRepository _repo;

  PhoneChangeStep _step = PhoneChangeStep.number;
  PhoneChangeStep get step => _step;

  PhoneChangeStart? _start;
  PhoneChangeStart? get start => _start;

  String _phone = '';

  Future<bool> sendCode(String raw) async {
    if (!validate({ContactField.phone: Validators.phone(raw)})) return false;
    _phone = ContactChangeViewModel.normalize(ContactKind.phone, raw);
    return _request();
  }

  Future<bool> resend() => resendIn() > 0 ? Future.value(false) : _request();

  Future<bool> _request() async {
    final phone = _phone;
    final result = await send(
      'start:$phone',
      (key) => _repo.startPhone(phone, key: key),
      fieldOf: (r, _) => [if (const {'telefon_gecersiz', 'telefon_ayni', 'telefon_baska_hesapta'}.contains(r)) ContactField.phone],
    );
    if (result case Success(:final data)) {
      _start = data;
      _step = PhoneChangeStep.codes;
      if (data.totpRequired) requireTotp();
      startResendTimer(data.resendSeconds);
      notify();
      return true;
    }
    return false;
  }

  /// true → telefon değişti, sheet kapanabilir.
  Future<bool> complete({required String oldCode, required String newCode, String totp = ''}) async {
    final start = _start;
    if (start == null) return false;
    final old = LiveContactFlow.digitsOf(oldCode), fresh = LiveContactFlow.digitsOf(newCode), otp = LiveContactFlow.digitsOf(totp);
    if (!validate({
      ContactField.oldCode: LiveContactFlow.codeIssue(old),
      ContactField.newCode: LiveContactFlow.codeIssue(fresh),
      if (totpRequired) ContactField.totp: LiveContactFlow.codeIssue(otp),
    })) {
      return false;
    }
    final totpCode = totpRequired ? otp : null;
    final result = await send(
      'complete:$_phone:$old:$fresh:$totpCode',
      (key) => _repo.completePhone(newPhone: _phone, start: start, oldCode: old, newCode: fresh, totp: totpCode, key: key),
      // Yanlış kod `hataliKodlar`'daki alan(lar)ın altında; liste yoksa genel uyarıda.
      fieldOf: (r, e) => switch (r) {
        'telefon_baska_hesapta' => const [ContactField.phone],
        'kod_gecersiz' => [
          for (final c in ContactChangeCodes.wrongCodes(e))
            if (c == 'eski') ContactField.oldCode else if (c == 'yeni') ContactField.newCode,
        ],
        _ => const [],
      },
    );
    return result is Success;
  }

  /// Numarayı düzelt: ilk adıma döner (TOTP gereksinimi korunur, kişinin hesabına bağlı).
  void editNumber() {
    final totp = totpRequired;
    resetFlow();
    if (totp) requireTotp();
    _step = PhoneChangeStep.number;
    _start = null;
    notify();
  }
}
