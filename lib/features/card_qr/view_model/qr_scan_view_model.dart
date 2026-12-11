import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/card/digital_card.dart';
import '../../../data/models/opportunities/counter_use.dart';
import '../../../data/repositories/card_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';

enum ScanPhase { scanning, submitting, success, failure }

/// D2 · QR Okut: okunan dönen jetonu konumla birlikte `POST /buan/qr-checkin`'e gönderir.
/// Kasada okutma QR'ı (`<site>/firsat-okut#f=&y=&k=`, karar 0010) okunursa fırsat kullanımı yapılır
/// (`POST firsatlar/okut`, konumsuz) ve sonuç [counterUse]'da döner.
class QrScanViewModel extends BaseViewModel {
  QrScanViewModel(this._repo, {Future<GeoPoint?> Function()? locate, OpportunityRepository? opportunities, String? siteUrl})
    : _locate = locate ?? _noGeo,
      _opportunities = opportunities,
      _siteUrl = siteUrl;

  final CardRepository _repo;
  final OpportunityRepository? _opportunities;
  final String? _siteUrl;
  final Future<GeoPoint?> Function() _locate;

  static Future<GeoPoint?> _noGeo() async => null;

  ScanPhase _phase = ScanPhase.scanning;
  ScanPhase get phase => _phase;

  QrCheckInResult? _result;
  QrCheckInResult? get result => _result;

  CounterUse? _counterUse;
  CounterUse? get counterUse => _counterUse;

  AppException? _error;
  AppException? get error => _error;

  bool _torch = false;
  bool get torch => _torch;

  String? _lastCode;

  /// Kamera her karede aynı kodu bildirebilir → yalnız tarama fazında ve yeni kodda işlenir.
  Future<void> onCode(String? raw) async {
    final code = raw?.trim() ?? '';
    if (code.isEmpty || _phase != ScanPhase.scanning) return;
    _lastCode = code;
    _phase = ScanPhase.submitting;
    _error = null;
    notify();
    final site = _siteUrl, opportunities = _opportunities;
    final counter = site == null ? null : CounterCode.tryParse(code, siteUrl: site);
    if (counter != null && opportunities != null) {
      final r = await opportunities.redeemAtCounter(counter);
      if (isDisposed) return;
      switch (r) {
        case Success(:final data):
          _counterUse = data;
          _phase = ScanPhase.success;
        case Failure(:final error):
          _error = error;
          _phase = ScanPhase.failure;
      }
      notify();
      return;
    }
    GeoPoint? geo;
    try {
      geo = await _locate();
    } on Object {
      geo = null;
    }
    final r = await _repo.checkIn(rotatingToken: code, geo: geo);
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _result = data;
        _phase = ScanPhase.success;
      case Failure(:final error):
        _error = error;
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
    _result = null;
    _counterUse = null;
    notify();
  }

  void setTorch(bool value) {
    _torch = value;
    notify();
  }
}
