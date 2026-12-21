import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/network/child_profile_codes.dart';
import '../../../../data/models/profile/child_link.dart';
import '../../../../data/repositories/child_link_repository.dart';
import '../../../../data/services/live/mappers/child_link_mapper.dart';
import '../../../profile/children/view_model/child_approval_poller.dart';

/// Velinin "Cihaz bağla" (kod + QR) ve "Bu cihazı çocuğa ata" ekranı ortak akışı.
enum ChildDeviceLinkMode { code, assign }

/// Ekranın sorunu (metni ekran seçer).
enum ChildDeviceLinkIssue {
  /// Yerel: beyan kutusu işaretlenmedi.
  declarationMissing,

  /// 422 `cocuk.beyan_gerekli`: metin güncellendi, yeniden okunup onaylanmalı (metin yeniden yüklendi).
  textUpdated,

  /// 422 `cocuk.merkez_hesabi_gerekli`: önce "Çocukları yenile".
  centralAccountRequired,

  /// 422 `cocuk.resit`.
  adult,

  /// 404 `cocuk.bulunamadi`.
  notFound,

  /// 409 `cocuk.cihaz_siniri` ([ChildDeviceLinkViewModel.deviceLimit]).
  deviceLimit,

  /// 400 `cocuk.veli_oturumu_gecersiz` (ata): oturum eskidi, yeniden giriş.
  parentSessionInvalid,

  /// Başka hata ([ChildDeviceLinkViewModel.failure]).
  other,
}

/// Velinin cihaz bağlama akışı (sözleşme `mobil-cocuk-profili.md` §3.1, §3.3):
///
/// 1. Aydınlatma metni `onay-metinleri/cocuk-profili`'den okunur ([load]); 404 / `aydinlatma_yok` → [unavailable]
///    (özellik kapalı). Metin uygulamada yazılmaz (karar 0048).
/// 2. Veli metni okur ve beyanı işaretler ([setDeclared]).
/// 3. [ChildDeviceLinkMode.code]: [requestCode] → 6 hane + QR, [expiresAt]'e geri sayım; süre bitince "Yeni kod al"
///    ([requestCode] yeniden; eskisi geçersizleşir). [ChildDeviceLinkMode.assign]: [assign] (ekran önce güçlü onay
///    sorar) → başarıda cihaz çocuk oturumuyla açıldı ([assigned]).
/// 4. `beyan_gerekli`: metin yeniden okunur, beyan sıfırlanır ve yeniden sorulur.
/// 5. Kod ekrandayken çocuğun cihazları ([devices], `GET cocuklar/{id}/oturumlar`) [pollEvery]'de bir okunur
///    (site `CocukCihazBaglaDiyalogu`: 5 sn); kod üretilmeden önce bilinmeyen bir oturum görününce [linkedDevice] dolar
///    ("Cihaz bağlandı"). Yoklama uygulama arka plandayken durur ([ChildApprovalPoller]), kodun süresi dolunca biter.
class ChildDeviceLinkViewModel extends BaseViewModel {
  ChildDeviceLinkViewModel(
    this._repo, {
    required this.childId,
    this.mode = ChildDeviceLinkMode.code,
    this.childName,
    DateTime Function()? now,
    Future<ApiResult<List<ChildLinkedDevice>>> Function()? devices,
    this.pollEvery = const Duration(seconds: 5),
  }) : _now = now ?? (() => DateTime.now().toUtc()),
       _devices = devices;

  final ChildLinkRepository _repo;
  final String childId;
  final ChildDeviceLinkMode mode;
  final DateTime Function() _now;
  final Future<ApiResult<List<ChildLinkedDevice>>> Function()? _devices;

  /// Çocuğun adı (başlık ve açıklamalar); bilinmiyorsa null.
  final String? childName;

  /// Kod ekrandayken cihaz listesinin yoklama aralığı.
  final Duration pollEvery;

  late final _poller = ChildApprovalPoller(every: pollEvery, onTick: () => unawaited(checkLinked()));

  /// Kod üretilmeden önce bağlı olan oturumlar (yeni cihaz bunlarda olmayandır); okunamadıysa null.
  Set<String>? _known;
  bool _checking = false;

  ChildLinkedDevice? _linked;

  /// Kod ekrandayken bağlanan cihaz ("Cihaz bağlandı: {cihaz}"); bağlanmadıysa null.
  ChildLinkedDevice? get linkedDevice => _linked;

  /// Cihazın bağlanması bekleniyor (yoklama çalışıyor).
  bool get polling => _poller.running;

  bool _loading = true;
  bool get loading => _loading;

  ChildConsentText? _text;
  ChildConsentText? get text => _text;

  /// Metin yayımlanmamış (404 / `aydinlatma_yok`): özellik kapalı.
  bool _unavailable = false;
  bool get unavailable => _unavailable;

  /// Metin okunamadı (ağ vb.); [load] yeniden dener.
  AppException? _loadError;
  AppException? get loadError => _loadError;

  bool _declared = false;
  bool get declared => _declared;

  bool _busy = false;
  bool get busy => _busy;

  ChildDeviceLinkIssue? _issue;
  ChildDeviceLinkIssue? get issue => _issue;

  AppException? _failure;
  AppException? get failure => _failure;

  ChildDeviceLimit? _limit;
  ChildDeviceLimit? get deviceLimit => _limit;

  ChildLinkCode? _code;

  /// Gösterilen kod (yalnız [ChildDeviceLinkMode.code]).
  ChildLinkCode? get code => _code;

  bool _assigned = false;

  /// Atama bitti: cihazdaki oturum artık çocuğun (ekran Keşfet'e gider).
  bool get assigned => _assigned;

  /// Kodun kalan süresi (bitmişse sıfır).
  Duration remaining() {
    final c = _code;
    if (c == null) return Duration.zero;
    final left = c.expiresAt.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  bool get expired => _code != null && remaining() == Duration.zero;

  Future<void> load() async {
    _loading = true;
    _loadError = null;
    notify();
    final r = await _repo.consentText();
    _loading = false;
    switch (r) {
      case Success(:final data):
        if (_text?.id != data.id || _text?.version != data.version) _declared = false;
        _text = data;
      case Failure(:final error):
        if (isChildLinkFeatureOff(error)) {
          _unavailable = true;
          _text = null;
        } else {
          _loadError = error;
        }
    }
    notify();
  }

  void setDeclared(bool value) {
    _declared = value;
    if (value && (_issue == ChildDeviceLinkIssue.declarationMissing || _issue == ChildDeviceLinkIssue.textUpdated)) {
      _issue = null;
    }
    notify();
  }

  /// Kod üretir (ilk kez ya da "Yeni kod oluştur"); eski kod sunucuda geçersizleşir. Önce bağlı cihazlar okunur
  /// (yeni cihazı ayırmak için), sonra yoklama başlar.
  Future<void> requestCode() => _run(() async {
    await _rememberDevices();
    final r = await _repo.createLinkCode(childId: childId, consentTextId: _text!.id);
    switch (r) {
      case Success(:final data):
        _code = data;
        _syncPoll();
        return null;
      case Failure(:final error):
        return error;
    }
  });

  Future<void> _rememberDevices() async {
    final load = _devices;
    if (load == null) return;
    final r = await load();
    // Okunamazsa eldeki liste kalır (ilk başarılı yoklama taban olur): yanlışlıkla "bağlandı" denmesin.
    if (r case Success(:final data)) _known = {for (final d in data) d.sessionId};
  }

  /// Yoklama: kod geçerliyken ve henüz cihaz bağlanmadıysa.
  void _syncPoll() {
    if (_devices != null && _code != null && !expired && _linked == null && !isDisposed) {
      _poller.start();
    } else {
      _poller.stop();
    }
  }

  /// Cihaz listesini bir kez okur; kod üretilmeden önce bilinmeyen oturum varsa bağlandı sayılır.
  @visibleForTesting
  Future<void> checkLinked() async {
    final load = _devices;
    if (load == null || _checking || _linked != null || _code == null) return;
    if (expired) return _syncPoll();
    _checking = true;
    final r = await load();
    _checking = false;
    if (isDisposed) return;
    if (r case Success(:final data)) {
      final known = _known;
      if (known == null) {
        _known = {for (final d in data) d.sessionId};
        return;
      }
      for (final d in data) {
        if (!known.contains(d.sessionId)) {
          _linked = d;
          break;
        }
      }
    }
    _syncPoll();
    if (_linked != null) notify();
  }

  /// "Bu cihazı çocuğa ata" (ekran güçlü onayı aldıktan sonra çağırır).
  Future<void> assign() => _run(() async {
    final r = await _repo.assignThisDevice(childId: childId, consentTextId: _text!.id);
    switch (r) {
      case Success():
        _assigned = true;
        return null;
      case Failure(:final error):
        return error;
    }
  });

  /// Beyan ve metin denetimi, istek, hata eşlemesi.
  Future<void> _run(Future<AppException?> Function() call) async {
    if (_busy || _assigned || _text == null) return;
    if (!_declared) {
      _issue = ChildDeviceLinkIssue.declarationMissing;
      notify();
      return;
    }
    _busy = true;
    _issue = null;
    _failure = null;
    _limit = null;
    notify();
    final error = await call();
    _busy = false;
    if (error != null) await _onError(error);
    notify();
  }

  Future<void> _onError(AppException e) async {
    final issue = issueOf(e);
    if (issue == null) {
      // Özellik bu arada kapatıldı.
      _unavailable = true;
      _code = null;
      return;
    }
    _issue = issue;
    switch (issue) {
      case ChildDeviceLinkIssue.textUpdated:
        // Güncel metni göster, beyanı yeniden iste.
        _declared = false;
        _code = null;
        final r = await _repo.consentText();
        if (r case Success(:final data)) _text = data;
        if (r case Failure(:final error) when isChildLinkFeatureOff(error)) _unavailable = true;
      case ChildDeviceLinkIssue.deviceLimit:
        _limit = ChildLinkMapper.deviceLimit(e);
      case ChildDeviceLinkIssue.other:
        _failure = e;
      default:
        _code = null;
    }
  }

  /// Sunucu hatası → sorun; özellik kapalıysa (`aydinlatma_yok`) null.
  @visibleForTesting
  static ChildDeviceLinkIssue? issueOf(AppException e) => switch (e) {
    AppException(code: ChildProfileCodes.disclosureMissing) => null,
    AppException(code: ChildProfileCodes.declarationRequired) => ChildDeviceLinkIssue.textUpdated,
    AppException(code: ChildProfileCodes.centralAccountRequired) => ChildDeviceLinkIssue.centralAccountRequired,
    AppException(code: ChildProfileCodes.adult) => ChildDeviceLinkIssue.adult,
    AppException(code: ChildProfileCodes.notFound) => ChildDeviceLinkIssue.notFound,
    AppException(code: ChildProfileCodes.deviceLimit) => ChildDeviceLinkIssue.deviceLimit,
    AppException(code: ChildProfileCodes.parentSessionInvalid) => ChildDeviceLinkIssue.parentSessionInvalid,
    _ => ChildDeviceLinkIssue.other,
  };

  @override
  void dispose() {
    _poller.dispose();
    super.dispose();
  }
}
