import '../../../core/base/base_view_model.dart';
import '../../../data/repositories/firm_repository.dart';

/// Profil menüsündeki "Firma paneli" girişi: yalnız bir iş ortağının yetkilisiyse görünür (`firma/yetkililigim`).
/// Davet kabul edilince ([FirmRepository.memberships]) kendiliğinden güncellenir.
class FirmEntryViewModel extends BaseViewModel {
  FirmEntryViewModel(this._repo) {
    _repo.memberships.addListener(notify);
  }

  final FirmRepository _repo;

  bool get visible => _repo.memberships.value.isNotEmpty;

  /// Okunamazsa son bilinen durum kalır (giriş kaybolmaz / yanlışlıkla görünmez).
  Future<void> load() async => _repo.loadMemberships();

  @override
  void dispose() {
    _repo.memberships.removeListener(notify);
    super.dispose();
  }
}
