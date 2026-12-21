import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/child_profile_codes.dart';
import '../../../data/models/card/digital_card.dart';
import '../../../data/models/opportunities/counter_use.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../data/repositories/card_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../buan/tasks/buan_task_events.dart';
import '../utils/geo.dart';

enum ScanPhase { scanning, submitting, success, failure }

/// D2 · QR Okut: okunan dönen jetonu konumla birlikte `POST /buan/qr-checkin`'e gönderir.
/// Kasada okutma QR'ı (`<site>/firsat-okut#f=&y=&k=`, karar 0010) okunursa fırsat kullanımı yapılır
/// (`POST firsatlar/okut`, konumsuz) ve sonuç [counterUse]'da döner.
///
/// Çocuk oturumu ([childAccess]): ekran BUAN ya da FIRSAT açıkken açılır; her dal kendi iznini ister (tesis girişi BUAN,
/// kasada fırsat FIRSAT), firma daveti veliye aittir. Kapalı dal istek göndermez, sunucunun 403'üyle aynı hata
/// gösterilir.
class QrScanViewModel extends BaseViewModel {
  QrScanViewModel(
    this._repo, {
    Future<GeoPoint?> Function()? locate,
    OpportunityRepository? opportunities,
    String? siteUrl,
    void Function(String code)? onFirmInvite,
    ChildAccess Function()? childAccess,
  }) : _childAccess = childAccess ?? _adult,
       _locate = locate ?? _noGeo,
       _opportunities = opportunities,
       _siteUrl = siteUrl,
       _onFirmInvite = onFirmInvite;

  final CardRepository _repo;
  final OpportunityRepository? _opportunities;
  final String? _siteUrl;
  final Future<GeoPoint?> Function() _locate;
  final void Function(String code)? _onFirmInvite;
  final ChildAccess Function() _childAccess;

  static ChildAccess _adult() => ChildAccess.adult;

  /// Çocukta bu dal kapalıysa sunucunun vereceği 403 (istek gitmez); açıksa null.
  AppException? _childBlock({ChildPermission? permission}) {
    final access = _childAccess();
    if (!access.isChild) return null;
    if (permission == null) return const ForbiddenException(code: ChildProfileCodes.parentRequired);
    if (access.allows(permission)) return null;
    return ForbiddenException(code: ChildProfileCodes.permissionOff, extras: {ChildProfileCodes.permissionExtra: permission.wire});
  }

  void _blocked(AppException e) {
    _error = e;
    _phase = ScanPhase.failure;
    notify();
  }

  /// Firma yetkili daveti (`<site>/firma/davet#k=<kod>`): yalnız sitenin kökeni ve yolu kabul edilir; değilse null.
  static String? firmInviteCode(String raw, {required String siteUrl}) {
    final uri = Uri.tryParse(raw.trim());
    final site = Uri.tryParse(siteUrl);
    if (uri == null || site == null || !uri.hasScheme) return null;
    if (uri.scheme != site.scheme || uri.host.toLowerCase() != site.host.toLowerCase() || uri.port != site.port) return null;
    if (uri.path.replaceAll(RegExp(r'/+$'), '') != '/firma/davet') return null;
    try {
      final k = Uri.splitQueryString(uri.fragment)['k']?.trim() ?? '';
      return k.isEmpty ? null : k;
    } on FormatException {
      return null;
    }
  }

  static Future<GeoPoint?> _noGeo() async => null;

  ScanPhase _phase = ScanPhase.scanning;
  ScanPhase get phase => _phase;

  QrCheckInResult? _result;
  QrCheckInResult? get result => _result;

  CounterUse? _counterUse;
  CounterUse? get counterUse => _counterUse;

  AppException? _error;
  AppException? get error => _error;

  /// Hata konum alınamadığı için mi ([GeoPoint.requiredCode]); öyleyse nedeni (bilinmiyorsa [GeoIssue.timeout]).
  GeoIssue? _geoIssue;
  GeoIssue? get geoIssue => _geoIssue;

  bool _torch = false;
  bool get torch => _torch;

  String? _lastCode;

  /// Kamera her karede aynı kodu bildirebilir → yalnız tarama fazında ve yeni kodda işlenir.
  Future<void> onCode(String? raw) async {
    final code = raw?.trim() ?? '';
    if (code.isEmpty || _phase != ScanPhase.scanning) return;
    final invite = _onFirmInvite, inviteSite = _siteUrl;
    final firmCode = inviteSite == null || invite == null ? null : firmInviteCode(code, siteUrl: inviteSite);
    if (firmCode != null) {
      _lastCode = code;
      if (_childBlock() case final e?) return _blocked(e);
      invite!(firmCode);
      return;
    }
    _lastCode = code;
    _phase = ScanPhase.submitting;
    _error = null;
    _geoIssue = null;
    notify();
    final site = _siteUrl, opportunities = _opportunities;
    final counter = site == null ? null : CounterCode.tryParse(code, siteUrl: site);
    if (counter != null && opportunities != null) {
      if (_childBlock(permission: ChildPermission.opportunity) case final e?) return _blocked(e);
      final r = await opportunities.redeemAtCounter(counter);
      if (isDisposed) return;
      switch (r) {
        case Success(:final data):
          _counterUse = data;
          _phase = ScanPhase.success;
          if (data.buanReward != null) BuanTaskEvents.changed();
        case Failure(:final error):
          _error = error;
          _phase = ScanPhase.failure;
      }
      notify();
      return;
    }
    if (_childBlock(permission: ChildPermission.buan) case final e?) return _blocked(e);
    GeoPoint? geo;
    GeoIssue? issue;
    try {
      geo = await _locate();
    } on GeoUnavailable catch (e) {
      issue = e.issue;
    } on Object {
      geo = null;
    }
    // Konumun zorunlu olup olmadığına servis karar verir (canlıda zorunlu, mock'ta değil).
    final r = await _repo.checkIn(rotatingToken: code, geo: geo);
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _result = data;
        _phase = ScanPhase.success;
        BuanTaskEvents.changed();
      case Failure(:final error):
        _error = error;
        _geoIssue = error.code == GeoPoint.requiredCode ? issue ?? GeoIssue.timeout : null;
        _phase = ScanPhase.failure;
    }
    notify();
  }

  /// Hata sonrası aynı kodu yeniden dener.
  Future<void> retry() async {
    final c = _lastCode;
    reset();
    if (c != null) await onCode(c);
  }

  void reset() {
    _phase = ScanPhase.scanning;
    _error = null;
    _geoIssue = null;
    _result = null;
    _counterUse = null;
    notify();
  }

  void setTorch(bool value) {
    _torch = value;
    notify();
  }
}
