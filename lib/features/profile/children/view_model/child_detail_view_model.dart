import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/network/child_profile_codes.dart';
import '../../../../data/models/profile/child_access.dart';
import '../../../../data/models/profile/child_link.dart';
import '../../../../data/models/profile/child_management.dart';
import '../../../../data/repositories/child_management_repository.dart';

/// PIN formunun sorunu (metni ekran seçer). İlk dördü ekrandaki ön denetimdir (sitedeki `pinSorunu` gibi); kesin
/// karar sunucunundur ([weak]).
enum ChildPinIssue {
  /// 4–6 rakam değil.
  length,

  /// Bütün rakamlar aynı (1111).
  same,

  /// Artan ya da azalan ardışık (1234, 4321).
  sequential,

  /// İki giriş aynı değil.
  mismatch,

  /// 400 `cocuk.pin_gecersiz`.
  weak,

  /// Başka hata ([ChildDetailViewModel.pinError]).
  other,
}

/// Sitenin ön denetimi (`utils/cocukProfili.ts` `pinSorunu`); eşleşme ayrıca.
ChildPinIssue? childPinIssue(String pin) {
  if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) return ChildPinIssue.length;
  final d = pin.codeUnits;
  if (d.every((c) => c == d.first)) return ChildPinIssue.same;
  bool step(int s) {
    for (var i = 1; i < d.length; i++) {
      if (d[i] - d[i - 1] != s) return false;
    }
    return true;
  }

  return step(1) || step(-1) ? ChildPinIssue.sequential : null;
}

/// Velinin çocuk ekranı (sözleşme `mobil-cocuk-profili.md` §6; sitede `hesabim/cocuk-profili/[id].vue`). Sitedeki gibi
/// tek kaynak özettir (`ozet`): cihazlar ve erişim onun içindedir; kaldırma ve PIN'den sonra özet yeniden okunur, izin
/// değişikliğinin yanıtı (güncel erişim) özete yazılır. Bekleyen çıkış istekleri ayrı kartın işidir
/// (`ChildSignOutRequestsViewModel`).
///
/// Özet 404 `cocuk.bulunamadi` dönerse liste eskimiştir: [notFound] true olur, ekran geri dönüp listeyi tazeler.
class ChildDetailViewModel extends BaseViewModel {
  ChildDetailViewModel(this._repo, {required this.childId, DateTime Function()? now})
    : _now = now ?? (() => DateTime.now().toUtc());

  final ChildManagementRepository _repo;
  final String childId;
  final DateTime Function() _now;

  static const pinMax = 6;

  bool _loading = true;
  bool get loading => _loading;

  ChildSummary? _summary;
  ChildSummary? get summary => _summary;

  /// Özet okunamadı (ekranın tamamı hata durumunda; [summary] varsa eski veri kalır).
  AppException? _error;
  AppException? get error => _error;

  bool _notFound = false;

  /// 404 `cocuk.bulunamadi`: çocuk listesi eskidi (ekran geri döner, liste tazelenir).
  bool get notFound => _notFound;

  String? _removingId;

  /// Kaldırılan cihazın oturum kimliği.
  String? get removingId => _removingId;

  ChildPermission? _savingPermission;

  /// Sunucuya giden izin: sitedeki gibi o sırada bütün anahtarlar pasif.
  ChildPermission? get savingPermission => _savingPermission;

  bool _savingPin = false;
  bool get savingPin => _savingPin;

  AppException? _pinError;

  /// [ChildPinIssue.other] hatası.
  AppException? get pinError => _pinError;

  DateTime now() => _now();

  List<ChildLinkedDevice> get devices => _summary?.devices ?? const [];

  ChildPermissionSettings? get access => _summary?.access;

  int? get deviceLimit => _summary?.deviceLimit ?? _summary?.access?.deviceLimit;

  /// Sitedeki `sinirDolu`: cihaz sayısı sınıra ulaştı (bağlama düğmeleri pasif).
  bool get limitReached {
    final limit = deviceLimit;
    return limit != null && devices.length >= limit;
  }

  bool get pinSet => _summary?.access?.pinSet ?? false;

  Future<void> load() async {
    final r = await _repo.summary(childId);
    if (isDisposed) return;
    _loading = false;
    switch (r) {
      case Success(:final data):
        _summary = data;
        _error = null;
      case Failure(:final error):
        _error = error;
        if (isChildNotFound(error)) _notFound = true;
    }
    notify();
  }

  AppException _fail(AppException e) {
    if (isChildNotFound(e)) _notFound = true;
    notify();
    return e;
  }

  /// Cihazı kaldırır (ekran önce onay sorar); başarıda özet yeniden okunur. Hata → döner.
  Future<AppException?> removeDevice(String sessionId) async {
    if (_removingId != null) return null;
    _removingId = sessionId;
    notify();
    final r = await _repo.removeDevice(childId, sessionId);
    _removingId = null;
    if (isDisposed) return null;
    if (r case Failure(:final error)) return _fail(error);
    final s = _summary;
    if (s != null) _summary = s.copyWith(devices: [...devices.where((d) => d.sessionId != sessionId)]);
    notify();
    await load();
    return null;
  }

  /// İzni değiştirir: anahtar hemen döner (iyimser), yalnız bu izin gider, sitedeki gibi istek sürerken bütün
  /// anahtarlar pasiftir; yanıt (güncel erişim) yazılır, hata gelirse eski hâline döner ve hata döner. Kurumun
  /// kapattığı izin gönderilmez.
  Future<AppException?> setPermission(ChildPermission permission, bool value) async {
    final s = _summary;
    final current = s?.access;
    final before = current?.of(permission);
    if (s == null || current == null || before == null || !before.institutionAllows || _savingPermission != null) {
      return null;
    }
    _savingPermission = permission;
    _summary = s.copyWith(access: current.replace(before.withValue(value)));
    notify();
    final r = await _repo.updatePermissions(childId, {permission: value});
    _savingPermission = null;
    if (isDisposed) return null;
    switch (r) {
      case Success(:final data):
        _summary = _summary?.copyWith(access: data);
        notify();
        return null;
      case Failure(:final error):
        _summary = _summary?.copyWith(access: current);
        return _fail(error);
    }
  }

  /// PIN formu: ön denetim (4–6 rakam, aynı/ardışık değil, iki giriş aynı), sonra `PUT pin`; başarıda özet yeniden
  /// okunur ve null döner.
  Future<ChildPinIssue?> setPin(String pin, String confirm) async {
    if (_savingPin) return null;
    _pinError = null;
    if (childPinIssue(pin) case final issue?) return issue;
    if (pin != confirm) return ChildPinIssue.mismatch;
    _savingPin = true;
    notify();
    final r = await _repo.setPin(childId, pin);
    _savingPin = false;
    if (isDisposed) return null;
    switch (r) {
      case Success():
        if (_summary case final s? when s.access != null) _summary = s.copyWith(access: s.access!.copyWith(pinSet: true));
        notify();
        await load();
        return null;
      case Failure(:final error):
        notify();
        if (error.code == ChildProfileCodes.pinInvalid) return ChildPinIssue.weak;
        _pinError = _fail(error);
        return ChildPinIssue.other;
    }
  }
}
