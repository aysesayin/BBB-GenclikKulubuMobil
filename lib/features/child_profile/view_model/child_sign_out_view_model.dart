import 'dart:async';

import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/child_profile_codes.dart';
import '../../../data/models/profile/child_sign_out.dart';
import '../../../data/repositories/child_profile_repository.dart';
import '../../profile/children/view_model/child_approval_poller.dart';

/// Çocuğun çıkış ekranındaki yol: velinin PIN'i ya da "Velimden iste".
enum ChildSignOutMode { pin, parent }

/// Çocuğun çıkışı (sözleşme `mobil-cocuk-profili.md` §5; site `CocukCikisDiyalogu.vue` ile aynı adımlar):
///
/// - **PIN:** `cocuk-oturumu/cikis`. Yanlışta kalan deneme ([remainingAttempts]), 5 yanlışta 15 dk kilit
///   ([lockedUntil]; kilitte alan kapalı, geri sayım). PIN tanımlı değilse ([pinAvailable] false ya da 422
///   `cocuk.pin_tanimsiz`) yalnız "Velimden iste".
/// - **Velimden iste:** `cikis-istegi` (aynı cihaz yeniden isterse aynı istek döner); [pollEvery]'de bir durum sorulur.
///   `ONAYLANDI` → çıkış; `SURESI_DOLDU` ya da 404 → [requestExpired] (yeni istek). Velinin söylediği 6 haneli kod da
///   girilebilir (`…/kod`); yanlışta [codeError], 5 yanlışta istek yanar (404 → süresi doldu sayılır).
/// - Yoklama yalnız ekran görünürken ([setVisible]) ve uygulama ön plandayken çalışır ([ChildApprovalPoller]).
/// - Herhangi bir uçta 401 (`oturum.gecersiz`): sunucu oturumu zaten yok, yerel oturum silinir.
///
/// Sunucu çıkışı onaylayınca (204 ya da `ONAYLANDI`) [onSignedOut] bir kez çağrılır (yerel oturum silinir, giriş
/// ekranı açılır) ve [done] dolar. PIN ve kod VM'de tutulmaz; yalnız istek anında gider.
class ChildSignOutViewModel extends BaseViewModel {
  ChildSignOutViewModel(
    this._repo, {
    required bool pinSet,
    required Future<void> Function() onSignedOut,
    DateTime Function()? now,
    this.pollEvery = const Duration(seconds: 5),
  }) : _pinAvailable = pinSet,
       _mode = pinSet ? ChildSignOutMode.pin : ChildSignOutMode.parent,
       _onSignedOut = onSignedOut,
       _now = now ?? (() => DateTime.now().toUtc());

  final ChildProfileRepository _repo;
  final Future<void> Function() _onSignedOut;
  final DateTime Function() _now;

  /// Velinin onayı beklenirken durum yoklama aralığı (sözleşme: 5 sn).
  final Duration pollEvery;

  static final _pinPattern = RegExp(r'^\d{4,6}$');
  static final _codePattern = RegExp(r'^\d{6}$');

  bool _pinAvailable;

  /// PIN alanı gösterilir mi (`pinTanimli`; 422 `pin_tanimsiz` gelince false).
  bool get pinAvailable => _pinAvailable;

  ChildSignOutMode _mode;
  ChildSignOutMode get mode => _mode;

  /// Sunucu PIN'in tanımlı olmadığını söyledi (ekran kısa açıklama gösterir).
  bool _pinNotSet = false;
  bool get pinNotSet => _pinNotSet;

  bool _busy = false;
  bool get busy => _busy;

  /// Genel hata (ağ, 5xx, 429…).
  AppException? _error;
  AppException? get error => _error;

  /// Son yanlış PIN'den sonra kalan deneme (`kalanDeneme`); bilinmiyorsa null.
  int? _remaining;
  int? get remainingAttempts => _remaining;
  bool _pinWrong = false;
  bool get pinWrong => _pinWrong;

  /// Yerel doğrulama: PIN 4–6 rakam değil.
  bool _pinMissing = false;
  bool get pinMissing => _pinMissing;

  DateTime? _lockedUntil;

  /// PIN kilidinin bitişi (`kilitBitis`, UTC); kilit yoksa null.
  DateTime? get lockedUntil => _lockedUntil;

  /// PIN şu an kilitli mi (saat ilerledikçe kendiliğinden açılır; ekran saniyede bir yeniden çizer).
  bool get locked => _lockedUntil != null && _now().isBefore(_lockedUntil!);

  /// Kilidin bitmesine kalan süre (kilit yoksa sıfır).
  Duration lockLeft() => _left(_lockedUntil);

  ChildSignOutRequest? _request;
  ChildSignOutRequest? get request => _request;

  /// İstek süresi doldu ya da yandı: "Yeniden iste".
  bool _expired = false;
  bool get requestExpired => _expired;

  /// İsteğin geçerliliğine kalan süre.
  Duration requestLeft() => _left(_request?.expiresAt);

  /// İstek bekliyor (yoklama isteniyor).
  bool get waiting => _request?.status == ChildSignOutRequestStatus.pending && !_expired && !_done;

  /// Kod alanının hatası (`kod_gecersiz`).
  bool _codeWrong = false;
  bool get codeWrong => _codeWrong;

  /// Yerel doğrulama: kod 6 rakam değil.
  bool _codeMissing = false;
  bool get codeMissing => _codeMissing;

  bool _done = false;

  /// Sunucu çıkışı onayladı (ya da oturum zaten yoktu); yerel oturum silindi.
  bool get done => _done;

  bool _visible = true;
  bool _checking = false;

  /// Yoklama sayacı çalışıyor (istek bekliyor, ekran görünür, uygulama ön planda).
  bool get polling => _poller.running;

  late final _poller = ChildApprovalPoller(every: pollEvery, onTick: () => unawaited(checkRequest(quiet: true)));

  Duration _left(DateTime? until) {
    if (until == null) return Duration.zero;
    final d = until.difference(_now());
    return d.isNegative ? Duration.zero : d;
  }

  /// Ekran görünür oldu / kapandı (üstüne başka sayfa açıldı): yoklama durur, görünür olunca hemen bir kez sorulur.
  void setVisible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    _syncPoll();
    if (visible && waiting) unawaited(checkRequest(quiet: true));
  }

  void _syncPoll() {
    if (waiting && _visible) {
      _poller.start();
    } else {
      _poller.stop();
    }
  }

  /// PIN ↔ "Velimden iste" geçişi (PIN tanımlı değilse PIN'e geçilmez).
  void showMode(ChildSignOutMode mode) {
    if (_busy || _done || mode == _mode || (mode == ChildSignOutMode.pin && !_pinAvailable)) return;
    _mode = mode;
    _error = null;
    notify();
  }

  void pinChanged() {
    if (!_pinMissing && !_pinWrong) return;
    _pinMissing = false;
    _pinWrong = false;
    notify();
  }

  void codeChanged() {
    if (!_codeMissing && !_codeWrong) return;
    _codeMissing = false;
    _codeWrong = false;
    notify();
  }

  /// Velinin PIN'i (4–6 rakam) ile çıkış.
  Future<void> submitPin(String raw) async {
    if (_busy || _done || !_pinAvailable || locked) return;
    final pin = raw.trim();
    _pinMissing = !_pinPattern.hasMatch(pin);
    if (_pinMissing) {
      _pinWrong = false;
      _error = null;
      notify();
      return;
    }
    _start();
    final r = await _repo.signOutWithPin(pin);
    _busy = false;
    if (isDisposed) return;
    switch (r) {
      case Success():
        return _finish();
      case Failure(:final error):
        if (error is UnauthorizedException) return _finish();
        switch (error.code) {
          case ChildProfileCodes.pinWrong:
            _pinWrong = true;
            _remaining = _int(error.extras[ChildProfileCodes.remainingAttemptsExtra]);
          case ChildProfileCodes.pinLocked:
            _lockedUntil = DateTime.tryParse('${error.extras[ChildProfileCodes.lockedUntilExtra] ?? ''}')?.toUtc();
            _remaining = null;
            // Bitiş okunamadıysa sunucunun kilit penceresi kadar (15 dk) kapalı tutulur.
            _lockedUntil ??= _now().add(const Duration(minutes: 15));
          case ChildProfileCodes.pinNotSet:
            _pinAvailable = false;
            _pinNotSet = true;
            _mode = ChildSignOutMode.parent;
          default:
            _error = error;
        }
    }
    notify();
  }

  /// "Velimden iste" / "Yeniden iste": istek açılır (bekleyen varsa sunucu onu döner), yoklama başlar.
  Future<void> askParent() async {
    if (_busy || _done) return;
    _start();
    final r = await _repo.requestSignOut();
    _busy = false;
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _expired = false;
        _codeWrong = false;
        _codeMissing = false;
        _mode = ChildSignOutMode.parent;
        _handle(data);
      case Failure(:final error):
        if (error is UnauthorizedException) return _finish();
        _error = error;
    }
    if (_done) return;
    _syncPoll();
    notify();
  }

  /// İsteğin durumu. [quiet] (yoklama): ağ hatası gösterilmez, sonraki yoklama yeniden dener.
  Future<void> checkRequest({bool quiet = false}) async {
    final request = _request;
    if (request == null || _done || _expired || _checking || (quiet && _busy)) return;
    _checking = true;
    final r = await _repo.signOutRequestStatus(request.id);
    _checking = false;
    if (isDisposed || _done || _request?.id != request.id) return;
    switch (r) {
      case Success(:final data):
        if (quiet && data == _request) return;
        _handle(data);
      case Failure(:final error):
        if (error is UnauthorizedException) return _finish();
        if (error is NotFoundException) {
          _markExpired();
        } else if (quiet) {
          return;
        } else {
          _error = error;
        }
    }
    if (_done) return;
    _syncPoll();
    notify();
  }

  /// Velinin söylediği 6 haneli kod.
  Future<void> submitCode(String raw) async {
    final request = _request;
    if (_busy || _done || request == null || _expired) return;
    final code = raw.replaceAll(RegExp(r'\D'), '');
    _codeMissing = !_codePattern.hasMatch(code);
    if (_codeMissing) {
      _codeWrong = false;
      _error = null;
      notify();
      return;
    }
    _start();
    final r = await _repo.signOutWithCode(request.id, code);
    _busy = false;
    if (isDisposed) return;
    switch (r) {
      case Success():
        return _finish();
      case Failure(:final error):
        if (error is UnauthorizedException) return _finish();
        if (error is NotFoundException) {
          _markExpired();
        } else if (error.code == ChildProfileCodes.codeInvalid) {
          _codeWrong = true;
        } else {
          _error = error;
        }
    }
    _syncPoll();
    notify();
  }

  void _handle(ChildSignOutRequest r) {
    _request = r;
    switch (r.status) {
      case ChildSignOutRequestStatus.approved:
        unawaited(_finish());
      case ChildSignOutRequestStatus.expired:
        _markExpired();
      case ChildSignOutRequestStatus.pending:
        break;
    }
  }

  void _markExpired() {
    _expired = true;
    _codeWrong = false;
    _poller.stop();
  }

  void _start() {
    _busy = true;
    _error = null;
    _pinWrong = false;
    _pinMissing = false;
    _codeWrong = false;
    _codeMissing = false;
    notify();
  }

  /// Sunucu oturumu kapattı (ya da oturum zaten yoktu): yerel oturum bir kez silinir.
  Future<void> _finish() async {
    if (_done) return;
    _done = true;
    _poller.stop();
    notify();
    await _onSignedOut();
  }

  static int? _int(Object? v) => switch (v) {
    final int i => i,
    final num n => n.toInt(),
    final String s => int.tryParse(s),
    _ => null,
  };

  @override
  void dispose() {
    _poller.dispose();
    super.dispose();
  }
}
