import '../../../../core/network/api_result.dart';
import '../../../../core/utils/validators.dart';
import '../../../../data/models/profile/contact_change.dart';
import '../../../../data/repositories/contact_change_repository.dart';
import 'live_contact_flow.dart';

enum EmailChangeStep { start, code, address }

/// Canlı e-posta değişimi (site ile aynı üç adım): 1) kayıtlı telefona (yoksa e-postaya) kod, 2) kod + yeni adres
/// (+ TOTP) → adrese kod gider, 3) adrese gelen kod → adres değişir. Bekleyen değişiklik iptal edilebilir.
class LiveEmailChangeViewModel extends LiveContactFlow {
  LiveEmailChangeViewModel(this._repo, {required super.reconnect, super.keyFactory, super.now});

  final ContactChangeRepository _repo;

  EmailChangeStep _step = EmailChangeStep.start;
  EmailChangeStep get step => _step;

  EmailChangeStart? _start;
  EmailChangeStart? get start => _start;

  EmailChangePending? _pending;
  EmailChangePending? get pending => _pending;

  /// Talep düştü: baştan başlanır, hata metni ilk adımda kalır.
  static const _restart = {'talep_gecersiz', 'bekleyen_yok'};

  Future<bool> sendCode() async {
    if (resendIn() > 0) return false;
    final result = await send('start', (key) => _repo.startEmail(key: key));
    if (result case Success(:final data)) {
      final totp = totpRequired || data.totpRequired;
      resetFlow();
      if (totp) requireTotp();
      _start = data;
      _step = EmailChangeStep.code;
      startResendTimer(data.resendSeconds);
      notify();
      return true;
    }
    return false;
  }

  Future<bool> submit({required String code, required String email, String totp = ''}) async {
    final start = _start;
    if (start == null) return false;
    final digits = LiveContactFlow.digitsOf(code), otp = LiveContactFlow.digitsOf(totp), address = email.trim();
    if (!validate({
      ContactField.code: LiveContactFlow.codeIssue(digits),
      ContactField.email: Validators.email(address),
      if (totpRequired) ContactField.totp: LiveContactFlow.codeIssue(otp),
    })) {
      return false;
    }
    final totpCode = totpRequired ? otp : null;
    final result = await send(
      'submit:${start.requestId}:$digits:$address:$totpCode',
      (key) => _repo.submitEmail(requestId: start.requestId, code: digits, newEmail: address, totp: totpCode, key: key),
      fieldOf: (r, _) => switch (r) {
        'eposta_gecersiz' || 'eposta_ayni' || 'eposta_baska_hesapta' => const [ContactField.email],
        'kod_gecersiz' => const [ContactField.code],
        _ => const [],
      },
    );
    switch (result) {
      case Success(:final data):
        resetFlow();
        _pending = data;
        _step = EmailChangeStep.address;
      case Failure(:final error) when _restart.contains(ContactChangeCodes.reason(error)):
        _backToStart();
      default:
        return false;
    }
    notify();
    return result is Success;
  }

  /// true → adres değişti, sheet kapanabilir.
  Future<bool> verify(String code) async {
    final digits = LiveContactFlow.digitsOf(code);
    if (!validate({ContactField.code: LiveContactFlow.codeIssue(digits)})) return false;
    final result = await send(
      'verify:$digits',
      (key) => _repo.verifyEmail(digits, key: key),
      fieldOf: (r, _) => [if (r == 'kod_gecersiz') ContactField.code],
    );
    // Adres kodu tükendi ya da süresi doldu (merkezde yeniden gönderme yok): değişiklik baştan başlar.
    if (result case Failure(:final error)
        when {..._restart, 'kod_suresi_doldu', 'deneme_hakki_bitti'}.contains(ContactChangeCodes.reason(error))) {
      _backToStart();
      notify();
    }
    return result is Success;
  }

  /// Bekleyen değişikliği iptal eder; başarıda ilk adıma döner.
  Future<bool> cancel() async {
    final result = await send('cancel', (_) => _repo.cancelEmail());
    if (result is! Success) return false;
    resetFlow();
    _start = null;
    _pending = null;
    _step = EmailChangeStep.start;
    notify();
    return true;
  }

  void _backToStart() {
    resetFlow(keepError: true);
    _start = null;
    _pending = null;
    _step = EmailChangeStep.start;
  }
}
