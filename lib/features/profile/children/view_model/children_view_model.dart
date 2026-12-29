import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../core/utils/validators.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../data/models/profile/child_profile.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../hesap_reconnect.dart';
import 'child_approval_view_model.dart';

/// Form alanına bağlı uyarılar. İşlemin açık / yeniden bağlan / yakında durumu [ChildrenViewModel.addState]'te.
enum ChildFormIssue { mernisFailed, alreadyAdded, overAge }

/// I4 · Çocuk işlemleri: liste + TCKN/doğum tarihi ve veli beyanıyla ekleme (kimlik doğrulaması sunucuda, <18 hem
/// istemcide hem sunucuda) ve kaldırma. Hepsi Gençlik Kulübü API'siyle; Bursa Hesabı'na yalnız yeniden giriş için
/// gidilir. KVKK: TCKN yalnız istek anında kullanılır, VM'de tutulmaz.
class ChildrenViewModel extends LoadableViewModel<List<ChildProfile>> {
  ChildrenViewModel(this._repo, {DateTime Function()? clock, String Function()? keyFactory, Future<AppException?> Function()? reconnect})
    : _clock = clock ?? DateTime.now,
      _newKey = keyFactory ?? uuidV4,
      _reconnect = reconnect ?? reconnectBursaHesap;

  final ProfileRepository _repo;
  final DateTime Function() _clock;
  final String Function() _newKey;
  final Future<AppException?> Function() _reconnect;

  static const adultAge = 18;

  bool _submitting = false;
  bool get submitting => _submitting;

  /// `auth/bursa-hesap/islemler`; okunamazsa "yakında" (ne form ne dış bağlantı).
  AccountOps _ops = AccountOps.allSoon;
  AccountOpState get addState => _ops.childAdd;
  AccountOpState get removeState => _ops.childRemove;
  bool get canAdd => addState == AccountOpState.open;

  bool _reconnecting = false;
  bool get reconnecting => _reconnecting;

  /// Kaldırılmakta olan çocuk (aynı anda tek kaldırma).
  String? _removingId;
  String? get removingId => _removingId;
  String? _removeKey, _removeKeyFor;

  bool _declared = false;
  bool get declared => _declared;

  bool _declarationMissing = false;
  bool get declarationMissing => _declarationMissing;

  ValidationIssue? _tcknIssue;
  ValidationIssue? get tcknIssue => _tcknIssue;

  /// Tarih alanı hatası: biçim / gelecek tarih.
  bool _dateInvalid = false, _dateFuture = false;
  bool get dateInvalid => _dateInvalid;
  bool get dateFuture => _dateFuture;

  ChildFormIssue? _issue;
  ChildFormIssue? get issue => _issue;

  AppException? _error;
  AppException? get error => _error;

  /// Ağ hatasından sonra aynı gönderimin tekrarı aynı anahtarı taşır; girdi değişince sıfırlanır.
  String? _idempotencyKey;

  /// Çocuk başka veliye bağlı (`409 cocuk_ekleme.veli_onayi_gerekli`): onayı istenebilecek veliler. Ekran bir kez
  /// alır ([takeApprovalParents]) ve veli onayı akışını açar.
  List<ChildApprovalParent>? _approvalParents;

  /// Veli onayı akışı açılacaksa velileri verir ve temizler; yoksa null.
  List<ChildApprovalParent>? takeApprovalParents() {
    final parents = _approvalParents;
    _approvalParents = null;
    return parents;
  }

  @override
  Future<ApiResult<List<ChildProfile>>> fetch() async {
    final (list, ops) = await (_repo.children(), _repo.accountOperations()).wait;
    _ops = ops.dataOrNull ?? AccountOps.allSoon;
    return list;
  }

  /// Çocuğun ekranından dönünce liste sessizce yenilenir: yükleme göstergesi yok, okunamazsa eldeki liste kalır.
  Future<void> reloadQuietly() async {
    final before = state;
    if (before is! ViewSuccess<List<ChildProfile>>) return;
    final result = await _repo.children();
    if (isDisposed || !identical(state, before)) return;
    if (result case Success(:final data, fromCache: false)) state = ViewSuccess(data);
  }

  /// "GG.AA.YYYY" → tarih; geçersizse null.
  static DateTime? parseDate(String text) {
    final m = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$').firstMatch(text.trim());
    if (m == null) return null;
    final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
    final date = DateTime(y, mo, d);
    if (date.year != y || date.month != mo || date.day != d || y < 1900) return null;
    return date;
  }

  void setDeclared(bool value) {
    _declared = value;
    if (value) _declarationMissing = false;
    notify();
  }

  /// Başarılıysa sonuç döner (eklenen çocuğun adı henüz bilinmeyebilir).
  Future<ChildAddResult?> add({required String tckn, required String birthDate}) async {
    if (_submitting || !canAdd) return null;
    final digits = tckn.replaceAll(RegExp(r'\D'), '');
    final date = parseDate(birthDate);
    final today = _clock();
    _tcknIssue = Validators.tckn(digits);
    _dateInvalid = date == null;
    _dateFuture = date != null && date.isAfter(today);
    _issue = (date != null && !_dateFuture && Validators.ageOn(date, today) >= adultAge) ? ChildFormIssue.overAge : null;
    _declarationMissing = !_declared;
    _error = null;
    if (_tcknIssue != null || _dateInvalid || _dateFuture || _issue != null || _declarationMissing || date == null) {
      notify();
      return null;
    }
    _submitting = true;
    notify();
    final key = _idempotencyKey ??= _newKey();
    final result = await _repo.addChild(tckn: digits, birthDate: date, idempotencyKey: key);
    _submitting = false;
    if (isDisposed) return null;
    switch (result) {
      case Success(:final data):
        _idempotencyKey = null;
        _declared = false;
        final list = state.dataOrNull ?? const <ChildProfile>[];
        final added = data.added;
        state = ViewSuccess(data.children ?? [...list.where((c) => c.id != added?.id), ?added]);
        return data;
      case Failure(:final error):
        if (error is! NetworkException) _idempotencyKey = null;
        _applyError(error);
        notify();
        return null;
    }
  }

  void _applyError(AppException e) {
    if (needsReconnect(e)) {
      _ops = _ops.copyWith(childAdd: AccountOpState.reconnect);
      return;
    }
    switch (e.code) {
      case 'cocuk_ekleme.tc_gecersiz':
        _tcknIssue = ValidationIssue.tcknInvalid;
      case 'cocuk_ekleme.dogum_tarihi_gecersiz':
        _dateInvalid = true;
      case 'cocuk_ekleme.beyan_gerekli':
        _declarationMissing = true;
      case 'cocuk_ekleme.resit':
        _issue = ChildFormIssue.overAge;
      case 'cocuk_ekleme.kimlik_dogrulanamadi':
        _issue = ChildFormIssue.mernisFailed;
      case 'cocuk_ekleme.zaten_bagli':
        // Sunucu listeyi yine eşitledi: bağlı çocuk listede görünsün.
        _issue = ChildFormIssue.alreadyAdded;
        unawaited(_reloadQuietly());
      case ChildApprovalCodes.needed:
        // Bağlı velilerden birinin onayı gerekiyor: T.C. ve doğum tarihi artık gerekmez (seçim kimliği isteyene ve
        // çocuğa bağlı). Veli listesi gelmediyse yalnız uyarı.
        final parents = ChildApprovalParent.listFrom(e.extras[ChildApprovalCodes.parentsExtra]);
        if (parents.isEmpty) {
          _error = e;
        } else {
          _approvalParents = parents;
          _declared = false;
        }
      case 'cocuk_ekleme.kapali' || 'cocuk_ekleme.yapilandirma_hatasi':
        // Sunucuda kapalı: kart "Yakında" olur (dış bağlantı yok).
        _ops = _ops.copyWith(childAdd: AccountOpState.soon);
      case null:
        // Mock (zarflı API) kod taşımaz: hata türünden çıkarılır.
        _issue = switch (e) {
          ForbiddenException() => ChildFormIssue.overAge,
          ConflictException() => ChildFormIssue.alreadyAdded,
          ValidationException() || NotFoundException() => ChildFormIssue.mernisFailed,
          _ => null,
        };
        if (_issue == null) _error = e;
      default:
        _error = e;
    }
  }

  /// Veli onayı akışı bitti: onaylandıysa liste sunucunun eşitlediği haliyle (gelmediyse yeniden okunur), çocuk zaten
  /// bağlıysa liste yeniden okunur, izin yetmediyse ekleme kartı "yeniden giriş" biçimine geçer.
  void finishApproval(ChildApprovalResult result) {
    switch (result.outcome) {
      case ChildApprovalOutcome.approved:
        final kids = result.request?.children;
        if (kids != null) {
          state = ViewSuccess(kids);
        } else {
          unawaited(_reloadQuietly());
        }
      case ChildApprovalOutcome.alreadyLinked:
        unawaited(_reloadQuietly());
      case ChildApprovalOutcome.reconnect:
        _ops = _ops.copyWith(childAdd: AccountOpState.reconnect);
        notify();
      case _:
        break;
    }
  }

  Future<void> _reloadQuietly() async {
    final r = await _repo.children();
    if (isDisposed) return;
    if (r case Success(:final data)) state = ViewSuccess(data);
  }

  bool _syncing = false;

  /// Canlı: listeyi Bursa Hesabı ile eşitler (aşağı çekince). Hata olursa liste korunur ve hata döner
  /// (ör. `merkezi_kimlik.yeniden_giris` → [reconnect] önerilir).
  Future<AppException?> sync() async {
    if (_syncing) return null;
    _syncing = true;
    final result = await _repo.refreshChildren();
    _syncing = false;
    if (isDisposed) return null;
    switch (result) {
      case Success(:final data):
        state = ViewSuccess(data);
        return null;
      case Failure(:final error):
        return error;
    }
  }

  /// Hata Bursa Hesabı'nda yeniden giriş gerektiriyor mu (oturumun merkez izni yetmiyor ya da merkez oturumu düştü).
  static bool needsReconnect(AppException e) =>
      e is UnauthorizedException ||
      const {
        'merkezi_kimlik.yeniden_giris',
        'cocuk_ekleme.scope_yetersiz',
        'cocuk_kaldirma.scope_yetersiz',
        'oturum.gecersiz',
      }.contains(e.code);

  /// Girişi uygulama içi pencerede yeniler (kişi oturumdan düşmez); başarıda işlem durumları ve liste yeniden
  /// okunur. Kişi pencereyi kapattıysa sessizce `null`.
  Future<AppException?> reconnect() async {
    if (_reconnecting) return null;
    _reconnecting = true;
    notify();
    final error = await _reconnect();
    if (error == null && !isDisposed) {
      final (list, ops) = await (_repo.children(), _repo.accountOperations()).wait;
      if (ops case Success(:final data)) _ops = data;
      if (list case Success(:final data) when !isDisposed) state = ViewSuccess(data);
    }
    _reconnecting = false;
    if (isDisposed) return null;
    notify();
    return error is CancelledException ? null : error;
  }

  /// Çocuğu veliden ayırır; başarıda `null`, liste sunucunun yanıtıyla güncellenir. Ağ hatasından sonra aynı
  /// çocuk için tekrar aynı anahtarı taşır. Durumu değiştiren hatalar (yeniden bağlan / kapalı) [removeState]'e yansır.
  Future<AppException?> remove(ChildProfile child) async {
    if (_removingId != null || removeState != AccountOpState.open) return const CancelledException();
    if (_removeKeyFor != child.id) {
      _removeKey = null;
      _removeKeyFor = child.id;
    }
    final key = _removeKey ??= _newKey();
    _removingId = child.id;
    notify();
    final result = await _repo.removeChild(id: child.id, idempotencyKey: key);
    _removingId = null;
    if (isDisposed) return null;
    switch (result) {
      case Success(:final data):
        _removeKey = null;
        state = ViewSuccess(data);
        return null;
      case Failure(:final error):
        if (error is! NetworkException) _removeKey = null;
        if (needsReconnect(error)) {
          _ops = _ops.copyWith(childRemove: AccountOpState.reconnect);
        } else if (error.code == 'cocuk_kaldirma.kapali' || error.code == 'cocuk_kaldirma.yapilandirma_hatasi') {
          _ops = _ops.copyWith(childRemove: AccountOpState.soon);
        } else if (error.code == 'cocuk_kaldirma.bulunamadi') {
          unawaited(_reloadQuietly());
        }
        notify();
        return error;
    }
  }

  /// Alan değişti: hatalar temizlenir, sonraki gönderim yeni anahtar alır.
  void clearIssues() {
    _idempotencyKey = null;
    if (_tcknIssue == null && !_dateInvalid && !_dateFuture && _issue == null && _error == null) return;
    _tcknIssue = null;
    _dateInvalid = _dateFuture = false;
    _issue = null;
    _error = null;
    notify();
  }
}
