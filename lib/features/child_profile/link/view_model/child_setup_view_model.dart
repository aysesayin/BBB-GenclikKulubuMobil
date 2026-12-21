import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/network/child_profile_codes.dart';
import '../../../../core/network/token_refresher.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../data/models/profile/child_link.dart';
import '../../../../data/repositories/child_link_repository.dart';
import '../../../../data/services/live/mappers/child_link_mapper.dart';
import '../child_link_qr.dart';

/// "Çocuk profili kur" ekranındaki sorun (metni ekran seçer).
enum ChildSetupIssue {
  /// Yerel: kod 6 rakam değil.
  codeFormat,

  /// 422 `cocuk.kod_gecersiz`: yanlış, süresi dolmuş ya da kullanılmış (hangisi olduğu söylenmez).
  codeInvalid,

  /// 422 `cocuk.deneme_asildi`.
  attemptsExceeded,

  /// 409 `cocuk.cihaz_siniri` ([ChildSetupViewModel.deviceLimit]); aynı kod 5 dakika içinde yeniden denenebilir.
  deviceLimit,

  /// Cihazda açık oturum var (yerelde bilinen ya da 409 `cocuk.oturum_acik`): önce çıkış.
  sessionOpen,

  /// 403 `vatandas.yasakli`.
  banned,

  /// 422 `cocuk.resit`: 18 yaş; kendi hesabıyla girer.
  adult,

  /// 429.
  rateLimited,

  /// QR'ın sürümü bilinmiyor: "Uygulamayı güncelle".
  outdatedQr,

  /// Başka hata ([ChildSetupViewModel.failure]).
  other,
}

/// Çocuğun cihazı: veliden alınan kodla ya da QR'la bağlanır (sözleşme `mobil-cocuk-profili.md` §3.2).
///
/// - Oturum açıkken bağlanılmaz ([needsSignOut]): ekran önce "Çıkış yap"ı gösterir. Sunucu yine de 409
///   `cocuk.oturum_acik` derse aynı yol.
/// - Elle yazılan koddan yalnız `kod`, QR'dan `baglamaId` + `kod` gider. QR çözümü saf işlevdedir ([ChildLinkQr]).
/// - Cihaz sınırında ([deviceLimit]) kod yanmaz: [retry] son denemeyi yeniden gönderir (kod VM'de yalnız bu yüzden
///   ve yalnız ekran açıkken tutulur).
/// - Başarıda ([done]) oturum çocuk oturumudur; ekran Keşfet'e gider.
class ChildSetupViewModel extends BaseViewModel {
  ChildSetupViewModel(this._repo, {required SessionController session}) : _session = session {
    _session.addListener(_onSession);
  }

  final ChildLinkRepository _repo;
  final SessionController _session;

  bool _busy = false;
  bool get busy => _busy;

  bool _done = false;
  bool get done => _done;

  ChildSetupIssue? _issue;
  ChildSetupIssue? get issue => _issue;

  AppException? _failure;
  AppException? get failure => _failure;

  ChildDeviceLimit? _limit;

  /// Cihaz sınırı dolu: sınır ve bağlı cihazlar (yalnız [ChildSetupIssue.deviceLimit]'te).
  ChildDeviceLimit? get deviceLimit => _limit;

  /// QR okuyucu bu uygulamanın QR'ı olmayan bir şey okudu (yok sayıldı); okuyucu ipucu gösterir.
  bool _scanIgnored = false;
  bool get scanIgnored => _scanIgnored;

  ({String code, String? linkId})? _last;

  /// Cihazda açık oturum var: önce "Çıkış yap".
  bool get needsSignOut => _session.isAuthenticated || _issue == ChildSetupIssue.sessionOpen;

  /// Açık oturumun sahibinin adı (yetişkin oturumunda "Bu cihazda {ad} oturumu açık"); bilinmiyorsa boş.
  String get signedInName => _session.isAuthenticated ? _session.user?.firstName.trim() ?? '' : '';

  /// Cihaz sınırından sonra aynı kod yeniden denenebilir.
  bool get canRetry => _issue == ChildSetupIssue.deviceLimit && _last != null && !_busy;

  void _onSession() {
    // Çıkış yapıldı: "önce çıkış" uyarısı kalkar.
    if (_session.isGuest && _issue == ChildSetupIssue.sessionOpen) _issue = null;
    notify();
  }

  void codeChanged() {
    if (_issue == null && _failure == null) return;
    if (_issue == ChildSetupIssue.sessionOpen) return;
    _issue = null;
    _failure = null;
    notify();
  }

  /// Elle yazılan kod (boşluk ve tire atılır).
  Future<void> submitCode(String raw) {
    final code = ChildLinkQr.cleanCode(raw);
    if (!ChildLinkQr.isCode(code)) {
      _issue = ChildSetupIssue.codeFormat;
      _failure = null;
      notify();
      return Future.value();
    }
    return _link(code: code);
  }

  /// QR okuyucunun okuduğu metin. Geçerliyse bağlanır ve true döner (okuyucu kapanır); bilinmeyen sürüm "Uygulamayı
  /// güncelle" der ve true döner; başka QR yok sayılır ([scanIgnored]) ve false döner (okuyucu açık kalır).
  bool onScanned(String? raw) {
    switch (ChildLinkQr.parse(raw)) {
      case ChildQrValid(:final linkId, :final code):
        _scanIgnored = false;
        unawaited(_link(code: code, linkId: linkId));
        return true;
      case ChildQrOutdated():
        _scanIgnored = false;
        _issue = ChildSetupIssue.outdatedQr;
        _failure = null;
        notify();
        return true;
      case ChildQrInvalid():
        if (!_scanIgnored) {
          _scanIgnored = true;
          notify();
        }
        return false;
    }
  }

  void scannerOpened() {
    _scanIgnored = false;
    notify();
  }

  Future<void> retry() {
    final last = _last;
    if (last == null) return Future.value();
    return _link(code: last.code, linkId: last.linkId);
  }

  Future<void> _link({required String code, String? linkId}) async {
    if (_busy || _done) return;
    if (_session.isAuthenticated) {
      _issue = ChildSetupIssue.sessionOpen;
      notify();
      return;
    }
    _busy = true;
    _issue = null;
    _failure = null;
    _limit = null;
    _last = (code: code, linkId: linkId);
    notify();
    final r = await _repo.linkThisDevice(code: code, linkId: linkId);
    _busy = false;
    switch (r) {
      case Success():
        _done = true;
        _last = null;
      case Failure(:final error):
        _issue = issueOf(error);
        if (_issue == ChildSetupIssue.deviceLimit) _limit = ChildLinkMapper.deviceLimit(error);
        if (_issue == ChildSetupIssue.other) _failure = error;
        if (_issue != ChildSetupIssue.deviceLimit) _last = null;
    }
    notify();
  }

  @visibleForTesting
  static ChildSetupIssue issueOf(AppException e) => switch (e) {
    AppException(code: ChildProfileCodes.codeInvalid) => ChildSetupIssue.codeInvalid,
    AppException(code: ChildProfileCodes.attemptsExceeded) => ChildSetupIssue.attemptsExceeded,
    AppException(code: ChildProfileCodes.deviceLimit) => ChildSetupIssue.deviceLimit,
    AppException(code: ChildProfileCodes.sessionOpen) => ChildSetupIssue.sessionOpen,
    AppException(code: ChildProfileCodes.adult) => ChildSetupIssue.adult,
    ForbiddenException(:final code) when TokenRefresher.rejectingCodes.contains(code) => ChildSetupIssue.banned,
    RateLimitException() => ChildSetupIssue.rateLimited,
    _ => ChildSetupIssue.other,
  };

  @override
  void dispose() {
    _session.removeListener(_onSession);
    super.dispose();
  }
}
