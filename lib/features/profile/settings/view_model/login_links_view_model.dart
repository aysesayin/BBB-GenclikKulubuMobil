import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/repositories/account_extras_repository.dart';

/// Ayarlar › Bağlı giriş yöntemleri (`profil/giris-baglantilari`). Merkezi girişte liste çoğunlukla boştur; boşsa ya da
/// okunamazsa bölüm hiç çizilmez (ekranın asıl içeriğini bekletmez).
class LoginLinksViewModel extends BaseViewModel {
  LoginLinksViewModel(this._repo);

  final AccountExtrasRepository _repo;

  List<LoginLink> _items = const [];
  List<LoginLink> get items => _items;

  String? _removingId;
  String? get removingId => _removingId;

  AppException? _error;
  AppException? get error => _error;

  Future<void> load() async {
    final r = await _repo.loginLinks();
    if (isDisposed) return;
    if (r case Success(:final data)) {
      _items = data;
      notify();
    }
  }

  Future<bool> remove(String id) async {
    if (_removingId != null) return false;
    _removingId = id;
    _error = null;
    notify();
    final r = await _repo.removeLoginLink(id);
    if (isDisposed) return false;
    _removingId = null;
    switch (r) {
      case Success():
        _items = [..._items.where((e) => e.id != id)];
        notify();
        return true;
      case Failure(:final error):
        // 404: başka cihazda zaten kaldırılmış.
        if (error is NotFoundException) _items = [..._items.where((e) => e.id != id)];
        _error = error is NotFoundException ? null : error;
        notify();
        return error is NotFoundException;
    }
  }
}
