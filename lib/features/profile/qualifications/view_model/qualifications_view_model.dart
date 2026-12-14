import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/child_profile.dart';
import '../../../../data/repositories/account_extras_repository.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../hesap_reconnect.dart';

/// Merkezin cevabı işlemi engelliyorsa ekranın geçeceği durum: izin yetmiyor → yeniden bağlan, uç kapalı → yakında.
AccountOpState? qualificationBlockOf(AppException e) => switch (e) {
  UnauthorizedException() => AccountOpState.reconnect,
  AppException(code: 'nitelik_basvuru.scope_yetersiz' || 'merkezi_kimlik.yeniden_giris') => AccountOpState.reconnect,
  AppException(code: 'nitelik_basvuru.kapali') => AccountOpState.soon,
  _ => null,
};

enum QualificationNotice { received, withdrawn }

/// Profil › Niteliklerim: kişi seçimi (kendisi / çocukları), Bursa Hesabı'ndaki nitelik ve başvurular, geri çekme.
/// İşlem durumu `auth/bursa-hesap/islemler` → `nitelikBasvurusu`; açık değilse liste istenmez.
class QualificationsViewModel extends LoadableViewModel<QualificationList> {
  QualificationsViewModel(this._repo, this._profile, {String Function()? keyFactory, Future<AppException?> Function()? reconnect})
    : _newKey = keyFactory ?? uuidV4,
      _reconnect = reconnect ?? reconnectBursaHesap;

  final AccountExtrasRepository _repo;
  final ProfileRepository _profile;
  final String Function() _newKey;
  final Future<AppException?> Function() _reconnect;

  static const _none = QualificationList(items: [], applicableTypes: []);

  bool _ready = false;

  AccountOpState _opState = AccountOpState.soon;
  AccountOpState get opState => _opState;

  List<ChildProfile> _children = const [];
  List<ChildProfile> get children => _children;

  /// Seçili kişi; `null` = kendisi.
  String? _childId;
  String? get childId => _childId;

  String? get childName => _children.where((c) => c.id == _childId).firstOrNull?.displayName;

  bool _reconnecting = false;
  bool get reconnecting => _reconnecting;

  String? _withdrawingId;
  String? get withdrawingId => _withdrawingId;

  AppException? _error;
  AppException? get error => _error;

  QualificationNotice? _notice;
  QualificationNotice? get notice => _notice;

  bool get canApply => _opState == AccountOpState.open && (state.dataOrNull?.applicableTypes.isNotEmpty ?? false);

  @override
  Future<ApiResult<QualificationList>> fetch() async {
    if (!_ready) {
      final (ops, kids) = await (_profile.accountOperations(), _profile.children()).wait;
      _opState = ops.dataOrNull?.qualification ?? AccountOpState.soon;
      _children = kids.dataOrNull ?? const [];
      _ready = true;
    }
    if (_opState != AccountOpState.open) return const Success(_none);
    final r = await _repo.qualifications(childId: _childId);
    if (r case Failure(:final error)) {
      if (qualificationBlockOf(error) case final block?) {
        _opState = block;
        return const Success(_none);
      }
    }
    return r;
  }

  Future<void> selectPerson(String? childId) async {
    if (childId == _childId) return;
    _childId = childId;
    _notice = null;
    _error = null;
    await load();
  }

  /// Başvuru sırasında merkez işlemi engelledi (sheet kapandı): ekran yeniden bağlan / yakında durumuna geçer.
  void block(AccountOpState opState) {
    _opState = opState;
    notify();
  }

  /// Başvuru sheet'i başarıyla kapandı.
  Future<void> applied() async {
    _notice = QualificationNotice.received;
    _error = null;
    await load();
  }

  Future<bool> withdraw(Qualification q) async {
    if (_withdrawingId != null || !q.withdrawable) return false;
    _withdrawingId = q.id;
    _error = null;
    _notice = null;
    notify();
    final r = await _repo.withdrawQualification(q.id, key: _newKey(), childId: _childId);
    if (isDisposed) return false;
    _withdrawingId = null;
    switch (r) {
      case Success():
        _notice = QualificationNotice.withdrawn;
        await load();
        return true;
      case Failure(:final error):
        if (qualificationBlockOf(error) case final block?) {
          _opState = block;
        } else {
          _error = error;
        }
        notify();
        return false;
    }
  }

  /// Yeni oturumla işlem durumu ve çocuk listesi baştan okunur.
  Future<void> reconnect() async {
    if (_reconnecting) return;
    _reconnecting = true;
    _error = null;
    notify();
    final e = await _reconnect();
    if (isDisposed) return;
    _reconnecting = false;
    if (e == null) {
      _ready = false;
      await load();
      return;
    }
    if (e is! CancelledException) _error = e;
    notify();
  }
}
