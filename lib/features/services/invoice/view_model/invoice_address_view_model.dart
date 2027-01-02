import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/services/invoice.dart';
import '../../../../data/repositories/invoice_repository.dart';

/// Adres uygulamadan yazılamıyor: [reconnect] oturum adres yazma izninden önce açılmış (yeniden giriş), [closed] Bursa
/// Hesabı adres yazmayı sunmuyor (kişi orada ekler).
enum InvoiceAddressBlock { reconnect, closed }

/// Fatura adresi formu (site `FaturaAdresiFormu`). Adres burada tutulmaz: [save] taslağı alır, gönderir, bırakır.
class InvoiceAddressViewModel extends BaseViewModel {
  /// [operations]: `auth/bursa-hesap/islemler`; yeniden bağlanma gerekiyorsa form doldurulmadan söylenir.
  InvoiceAddressViewModel(
    this._repo, {
    required Future<ApiResult<AccountOps>> Function() operations,
    required Future<AppException?> Function() reconnect,
  }) : _operations = operations,
       _reconnect = reconnect;

  final InvoiceRepository _repo;
  final Future<ApiResult<AccountOps>> Function() _operations;
  final Future<AppException?> Function() _reconnect;

  InvoiceAddressOptions? _options;
  InvoiceAddressOptions? get options => _options;

  /// Liste alınamadı.
  AppException? _loadError;
  AppException? get loadError => _loadError;

  InvoiceAddressBlock? _block;
  InvoiceAddressBlock? get block => _block;

  Set<InvoiceAddressField> _invalid = const {};
  Set<InvoiceAddressField> get invalid => _invalid;

  /// Alana bağlı olmayan kayıt (ya da yeniden giriş) hatası.
  AppException? _error;
  AppException? get error => _error;

  bool _busy = false;
  bool get busy => _busy;

  /// Yanıtsız kalan gönderimin anahtarı; form değişince ya da yanıt gelince yenilenir.
  String? _key;

  static const _fieldCodes = {
    'fatura_adresi.il_gecersiz': InvoiceAddressField.city,
    'fatura_adresi.ilce_gecersiz': InvoiceAddressField.district,
    'fatura_adresi.adres_gecersiz': InvoiceAddressField.address,
  };

  static InvoiceAddressBlock? blockOf(String? code) => switch (code) {
    'fatura_adresi.scope_yetersiz' || 'merkezi_kimlik.yeniden_giris' => InvoiceAddressBlock.reconnect,
    'fatura_adresi.kapali' => InvoiceAddressBlock.closed,
    _ => null,
  };

  Future<void> load() async {
    _loadError = null;
    notify();
    final (options, ops) = await (_repo.addressOptions(), _operations()).wait;
    if (isDisposed) return;
    switch (options) {
      case Success(:final data):
        _options = data;
      case Failure(:final error):
        _block = blockOf(error.code);
        if (_block == null) _loadError = error;
    }
    if (ops.dataOrNull?.profileEdit == AccountOpState.reconnect) _block = InvoiceAddressBlock.reconnect;
    notify();
  }

  /// Kişi [field]'i değiştirdi.
  void edited(InvoiceAddressField field) {
    _key = null;
    if (!_invalid.contains(field) && _error == null) return;
    _invalid = {..._invalid}..remove(field);
    _error = null;
    notify();
  }

  /// Adresi Bursa Hesabı'na yazar; kaydedildiyse true.
  Future<bool> save(InvoiceAddress draft) async {
    final options = _options;
    if (_busy || options == null) return false;
    _error = null;
    _invalid = draft.invalidFields(options);
    if (_invalid.isNotEmpty) {
      notify();
      return false;
    }
    _busy = true;
    notify();
    final r = await _repo.saveAddress(draft.normalized, key: _key ??= uuidV4());
    if (isDisposed) return false;
    _busy = false;
    switch (r) {
      case Success():
        _key = null;
        notify();
        return true;
      case Failure(:final error):
        if (error is! NetworkException) _key = null;
        _block = blockOf(error.code);
        if (_fieldCodes[error.code] case final field?) {
          _invalid = {field};
        } else if (_block == null) {
          _error = error;
        }
        notify();
        return false;
    }
  }

  /// "Yeniden bağlan": giriş uygulama içi pencerede yenilenir, form yeniden açılır.
  Future<void> reconnect() async {
    if (_busy) return;
    _busy = true;
    _error = null;
    notify();
    final e = await _reconnect();
    if (isDisposed) return;
    _busy = false;
    if (e == null) {
      _block = null;
      notify();
      return load();
    }
    if (e is! CancelledException) _error = e;
    notify();
  }
}
