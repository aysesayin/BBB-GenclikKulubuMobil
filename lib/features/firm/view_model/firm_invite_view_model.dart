import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/firm/firm.dart';
import '../../../data/repositories/firm_repository.dart';

enum FirmInviteStep {
  /// Kod girilecek (bağlantı yok ya da geçersiz biçim).
  enterCode,
  loading,

  /// Davet bilgisi gösteriliyor, kabul bekleniyor.
  ready,
  accepting,

  /// Kabul edildi ya da zaten yetkili (409): [FirmInviteViewModel.firm] doluysa panele gidilir.
  done,

  /// Davet geçersiz / süresi dolmuş / işlenemedi ([FirmInviteViewModel.error]).
  failed,
}

/// Firma yetkiliği daveti: `<site>/firma/davet#k=<43 karakter>` bağlantısı (ya da yalnız kod) → bilgi → kabul.
class FirmInviteViewModel extends BaseViewModel {
  FirmInviteViewModel(this._repo, {String? code}) {
    final parsed = code == null ? null : parseCode(code);
    if (parsed != null) _code = parsed;
  }

  static final _codePattern = RegExp(r'^[A-Za-z0-9_-]{43}$');
  static const invalidCode = 'firma.davet_gecersiz';
  static const expired = 'firma.davet_suresi_doldu';
  static const alreadyMember = 'firma.zaten_yetkili';

  final FirmRepository _repo;
  String? _code;

  FirmInviteStep _step = FirmInviteStep.enterCode;
  FirmInviteStep get step => _step;

  FirmInvite? _invite;
  FirmInvite? get invite => _invite;

  /// Kabulden sonra yetkili olunan firma (409'da bilinmez: null).
  FirmSummary? _firm;
  FirmSummary? get firm => _firm;

  AppException? _error;
  AppException? get error => _error;

  /// Kabul 409 döndü: kişi zaten bu firmanın yetkilisi.
  bool get alreadyMemberResult => _step == FirmInviteStep.done && _error?.code == alreadyMember;

  /// Bağlantıdan (`#k=`, `?k=`) ya da düz metinden kodu çıkarır; 43 karakterlik base64url değilse null.
  static String? parseCode(String input) {
    final raw = input.trim();
    if (raw.isEmpty) return null;
    var code = raw;
    final uri = Uri.tryParse(raw);
    if (uri != null && (uri.hasScheme || raw.contains('#') || raw.contains('?'))) {
      final params = <String, String>{...uri.queryParameters};
      try {
        if (uri.fragment.isNotEmpty) params.addAll(Uri.splitQueryString(uri.fragment));
      } on FormatException {
        return null;
      }
      code = params['k']?.trim() ?? '';
    }
    return _codePattern.hasMatch(code) ? code : null;
  }

  /// Bağlantıyla açıldıysa davet bilgisini yükler.
  Future<void> start() async {
    if (_code != null) await _loadInfo();
  }

  /// Elle girilen bağlantı ya da kod; biçim geçersizse 404 gibi "geçersiz davet" gösterilir.
  Future<void> submit(String input) async {
    final code = parseCode(input);
    if (code == null) {
      _error = const NotFoundException(code: invalidCode);
      _step = FirmInviteStep.failed;
      notify();
      return;
    }
    _code = code;
    await _loadInfo();
  }

  Future<void> _loadInfo() async {
    _step = FirmInviteStep.loading;
    _error = null;
    notify();
    final r = await _repo.inviteInfo(_code!);
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _invite = data;
        _step = FirmInviteStep.ready;
      case Failure(:final error):
        _error = error;
        _step = FirmInviteStep.failed;
    }
    notify();
  }

  Future<void> accept() async {
    final code = _code;
    if (code == null || _step != FirmInviteStep.ready) return;
    _step = FirmInviteStep.accepting;
    notify();
    final r = await _repo.acceptInvite(code);
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _firm = data;
        _step = FirmInviteStep.done;
      case Failure(:final error) when error.code == alreadyMember:
        _error = error;
        _step = FirmInviteStep.done;
      case Failure(:final error):
        _error = error;
        _step = FirmInviteStep.failed;
    }
    notify();
  }

  /// Hata kartından yeniden kod girişine dön.
  void reset() {
    _step = FirmInviteStep.enterCode;
    _error = null;
    _invite = null;
    notify();
  }
}
