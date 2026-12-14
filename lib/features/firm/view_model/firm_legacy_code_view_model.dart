import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/firm/firm.dart';
import '../../../data/repositories/firm_repository.dart';

/// Eski kasada kodu (`GKF-…` ya da 6 haneli yedek kod): önce doğrulanır, geçerli ve kullanılmamışsa "kullanıldı"
/// işaretlenir. Yedek kodda fırsat seçmek gerekir (422 `firsat.firsat_secilmeli`).
class FirmLegacyCodeViewModel extends BaseViewModel {
  FirmLegacyCodeViewModel(this._repo, {required this.firmId, this.onUsed});

  /// Sitedeki giriş alanıyla aynı üst sınır.
  static const maxLength = 24;

  final FirmRepository _repo;
  final String firmId;

  /// Kullanım işaretlenince (kullanım listesi yenilensin).
  final void Function()? onUsed;

  FirmCodeCheck? _result;
  FirmCodeCheck? get result => _result;

  AppException? _error;
  AppException? get error => _error;

  bool _busy = false;
  bool get busy => _busy;

  /// Son doğrulanan kod ve fırsat: "Kullanıldı" aynı değerlerle gönderilir.
  String? _code, _offerId;

  /// Kod alanı değişince eski sonuç gizlenir.
  void clear() {
    if (_result == null && _error == null) return;
    _result = null;
    _error = null;
    notify();
  }

  Future<void> verify(String input, {String? offerId}) async {
    final code = input.trim();
    if (code.isEmpty || _busy) return;
    _code = code;
    _offerId = offerId;
    await _run(() => _repo.verifyLegacyCode(firmId, code: code, offerId: offerId));
  }

  Future<void> markUsed() async {
    final code = _code;
    if (code == null || !(_result?.usable ?? false) || _busy) return;
    final ok = await _run(() => _repo.useLegacyCode(firmId, code: code, offerId: _offerId));
    if (ok) onUsed?.call();
  }

  Future<bool> _run(Future<ApiResult<FirmCodeCheck>> Function() call) async {
    _busy = true;
    _error = null;
    notify();
    final r = await call();
    if (isDisposed) return false;
    _busy = false;
    switch (r) {
      case Success(:final data):
        _result = data;
      case Failure(:final error):
        _result = null;
        _error = error;
    }
    notify();
    return r is Success;
  }
}
