import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../data/repositories/profile_repository.dart';
import 'children_view_model.dart';

/// Akışın adımı: [pick] bağlı veli seçimi · [code] velinin verdiği kod · [waiting] velinin kendi hesabından onayı.
enum ChildApprovalStep { pick, code, waiting }

/// Hata olmayan bilgi notu: [codeResent] yeni kod gitti · [noCode] veliye kod gönderilemiyor, onayı beklenir ·
/// [stillPending] durum soruldu, veli henüz karar vermedi.
enum ChildApprovalNote { codeResent, noCode, stillPending }

/// Akışın sonu (sheet kapanır, sonuç çocuk listesine yansır): [approved] çocuk bağlandı · [rejected] veli reddetti ·
/// [expired] isteğin süresi doldu · [closed] istek artık geçerli değil (bulunamadı / kapandı) · [cancelled] isteyen
/// iptal etti · [selectionExpired] veli seçiminin süresi doldu · [alreadyLinked] çocuk zaten bağlı · [reconnect]
/// oturumun Bursa Hesabı izni yetmiyor (yeniden giriş).
enum ChildApprovalOutcome { approved, rejected, expired, closed, cancelled, selectionExpired, alreadyLinked, reconnect }

class ChildApprovalResult {
  const ChildApprovalResult(this.outcome, {this.request});

  final ChildApprovalOutcome outcome;

  /// Son okunan istek (onaylandıysa güncel çocuk listesiyle).
  final ChildApprovalRequest? request;
}

/// Veli onayı — isteyen tarafı (hesap karar 0005; site `CocukEkleFormu` ile aynı adımlar): veli seç → onay iste →
/// velinin kodunu gir ya da velinin hesabından onaylamasını bekle (beklerken durum [pollEvery]'de bir sorulur). İstek
/// Bursa Hesabı'nda 24 saat yaşar, iptal edilebilir. Kod VM'de tutulmaz; yalnız istek anında gider.
class ChildApprovalViewModel extends BaseViewModel {
  ChildApprovalViewModel(
    this._repo, {
    required List<ChildApprovalParent> parents,
    String Function()? keyFactory,
    DateTime Function()? now,
    this.pollEvery = const Duration(seconds: 10),
  }) : parents = List.unmodifiable(parents),
       _selectedId = parents.isEmpty ? null : parents.first.selectionId,
       _newKey = keyFactory ?? uuidV4,
       _now = now ?? DateTime.now;

  final ProfileRepository _repo;
  final String Function() _newKey;
  final DateTime Function() _now;

  /// Velinin onayı beklenirken durum yoklama aralığı.
  final Duration pollEvery;

  final List<ChildApprovalParent> parents;

  String? _selectedId;
  String? get selectedId => _selectedId;
  ChildApprovalParent? get selectedParent => parents.where((p) => p.selectionId == _selectedId).firstOrNull;

  ChildApprovalStep _step = ChildApprovalStep.pick;
  ChildApprovalStep get step => _step;

  ChildApprovalRequest? _request;
  ChildApprovalRequest? get request => _request;

  /// Onay isteme, kod onaylama, yeniden gönderme.
  bool _busy = false;
  bool get busy => _busy;

  /// "Durumu yenile" (elle ya da yoklama).
  bool _checking = false;
  bool get checking => _checking;

  bool _cancelling = false;
  bool get cancelling => _cancelling;

  bool get anyBusy => _busy || _checking || _cancelling;

  /// Formun genel uyarısı.
  AppException? _error;
  AppException? get error => _error;

  /// Kod alanının hatası (`kod_gecersiz` + `kalanDeneme`, `kod_suresi_doldu`, `deneme_hakki_bitti`).
  AppException? _codeError;
  AppException? get codeError => _codeError;

  /// Yerel doğrulama: kod 4–10 hane değil.
  bool _codeMissing = false;
  bool get codeMissing => _codeMissing;

  ChildApprovalNote? _note;
  ChildApprovalNote? get note => _note;

  ChildApprovalResult? _result;

  /// Dolunca akış biter; sheet bu sonuçla kapanır.
  ChildApprovalResult? get result => _result;

  /// Velinin maskeli adı (istekten, yoksa seçimden); bilinmiyorsa null.
  String? get parentName => _request?.parentMaskedName ?? selectedParent?.maskedName;

  /// Kod kanalı (`sms` | `eposta`); null → kod girilemez.
  String? get codeChannel => _request?.codeChannel ?? selectedParent?.codeChannel;

  DateTime? _resendAt;

  /// Kodun yeniden istenebilmesine kalan saniye (0 → hemen).
  int resendIn() {
    final at = _resendAt;
    if (at == null) return 0;
    final left = at.difference(_now()).inMilliseconds;
    return left <= 0 ? 0 : (left / 1000).ceil();
  }

  // Yanıtı gelmemiş (ağ hatası) istek aynı seçimle tekrarlanırsa aynı anahtar gider; başka her durumda yenisi.
  String? _key, _keyFor;
  Timer? _poll;

  void select(String selectionId) {
    if (anyBusy || _selectedId == selectionId) return;
    _selectedId = selectionId;
    _error = null;
    notify();
  }

  /// Seçilen veliden onay ister. Kod gönderildiyse kod adımı, gönderilemediyse bekleme adımı açılır.
  Future<void> requestApproval() async {
    final selection = _selectedId;
    if (anyBusy || selection == null || _result != null) return;
    if (_keyFor != selection) {
      _key = null;
      _keyFor = selection;
    }
    final key = _key ??= _newKey();
    _start();
    final r = await _repo.requestChildApproval(selectionId: selection, idempotencyKey: key);
    _busy = false;
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _key = null;
        _request = data;
        if (data.codeChannel != null && data.codeSent) {
          _step = ChildApprovalStep.code;
          _startResendTimer(data.resendSeconds);
        } else {
          _wait();
        }
        // Aynı veliye açık istek varsa merkez onu döner; o arada karara bağlanmış olabilir.
        _handleStatus(data);
      case Failure(:final error):
        if (error is! NetworkException) _key = null;
        _fail(error);
    }
    notify();
  }

  /// Velinin verdiği kod (4–10 hane; boşluk ve ayraçlar atılır).
  Future<void> submitCode(String raw) async {
    final request = _request;
    if (anyBusy || request == null || _result != null) return;
    final code = raw.replaceAll(RegExp(r'\D'), '');
    _codeMissing = !RegExp(r'^\d{4,10}$').hasMatch(code);
    if (_codeMissing) {
      _codeError = null;
      _error = null;
      notify();
      return;
    }
    _start();
    final r = await _repo.submitChildApprovalCode(request.id, code);
    _busy = false;
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _handleStatus(data);
      case Failure(:final error):
        _fail(error);
    }
    notify();
  }

  /// Veliye kodu yeniden gönderir; süre dolmadan çağrılmaz.
  Future<void> resend() async {
    final request = _request;
    if (anyBusy || request == null || resendIn() > 0 || _result != null) return;
    _start();
    final r = await _repo.resendChildApprovalCode(request.id);
    _busy = false;
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _codeError = null;
        _note = ChildApprovalNote.codeResent;
        _startResendTimer(data.resendSeconds);
      case Failure(:final error):
        _fail(error);
    }
    notify();
  }

  /// "Durumu yenile". [quiet]: yoklamadan; bağlantı hatası gösterilmez, istek bekliyorsa not düşülmez.
  Future<void> checkStatus({bool quiet = false}) async {
    final request = _request;
    if (request == null || _checking || _cancelling || _result != null) return;
    if (quiet && _busy) return;
    _checking = true;
    if (!quiet) {
      _error = null;
      _note = null;
    }
    notify();
    final r = await _repo.childApprovalStatus(request.id);
    _checking = false;
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _handleStatus(data);
        if (!quiet && data.status == ChildApprovalStatus.pending) _note = ChildApprovalNote.stillPending;
      case Failure(:final error):
        if (!quiet || error is! NetworkException) _fail(error);
    }
    notify();
  }

  /// Bekleyen isteği iptal eder; istek zaten yoksa da akış "kapandı" diye biter.
  Future<void> cancel() async {
    final request = _request;
    if (request == null || _cancelling || _busy || _result != null) return;
    _cancelling = true;
    _error = null;
    _note = null;
    notify();
    final r = await _repo.cancelChildApproval(request.id);
    _cancelling = false;
    if (isDisposed) return;
    switch (r) {
      case Success():
        _finish(ChildApprovalOutcome.cancelled);
      case Failure(:final error):
        _fail(error);
    }
    notify();
  }

  /// Bekleme adımından kod adımına (kod kanalı varsa).
  void enterCode() {
    if (codeChannel == null || _result != null) return;
    _stopPolling();
    _step = ChildApprovalStep.code;
    _note = null;
    _error = null;
    notify();
  }

  /// Kod alanı değişti: kod hatası temizlenir.
  void codeChanged() {
    if (_codeError == null && !_codeMissing) return;
    _codeError = null;
    _codeMissing = false;
    notify();
  }

  void _start() {
    _busy = true;
    _error = null;
    _codeError = null;
    _codeMissing = false;
    _note = null;
    notify();
  }

  void _startResendTimer(int seconds) => _resendAt = seconds > 0 ? _now().add(Duration(seconds: seconds)) : null;

  void _wait() {
    _step = ChildApprovalStep.waiting;
    _stopPolling();
    _poll = Timer.periodic(pollEvery, (_) => unawaited(checkStatus(quiet: true)));
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  void _handleStatus(ChildApprovalRequest r) {
    _request = r;
    switch (r.status) {
      case ChildApprovalStatus.pending:
        break;
      case ChildApprovalStatus.approved:
        _finish(ChildApprovalOutcome.approved);
      case ChildApprovalStatus.rejected:
        _finish(ChildApprovalOutcome.rejected);
      case ChildApprovalStatus.expired:
        _finish(ChildApprovalOutcome.expired);
      case ChildApprovalStatus.cancelled:
        _finish(ChildApprovalOutcome.cancelled);
    }
  }

  void _finish(ChildApprovalOutcome outcome) {
    _stopPolling();
    _result = ChildApprovalResult(outcome, request: _request);
  }

  void _fail(AppException e) {
    if (ChildrenViewModel.needsReconnect(e)) {
      _finish(ChildApprovalOutcome.reconnect);
      return;
    }
    switch (e.code) {
      case ChildApprovalCodes.selectionInvalid:
        _finish(ChildApprovalOutcome.selectionExpired);
      case ChildApprovalCodes.closed || ChildApprovalCodes.notFound:
        _finish(ChildApprovalOutcome.closed);
      case ChildApprovalCodes.alreadyLinked:
        _finish(ChildApprovalOutcome.alreadyLinked);
      case ChildApprovalCodes.codeInvalid || ChildApprovalCodes.codeRequired:
        _codeError = e;
      case ChildApprovalCodes.codeExpired || ChildApprovalCodes.triesExhausted:
        // Yeni kod hemen istenebilir.
        _codeError = e;
        _resendAt = null;
      case ChildApprovalCodes.noCode:
        _wait();
        _note = ChildApprovalNote.noCode;
      default:
        _error = e;
        // 429 (`cok_sik`): yeniden gönderim sunucunun verdiği süre dolana kadar kapalı.
        if (e case RateLimitException(:final retryAfterSeconds?)) _startResendTimer(retryAfterSeconds);
    }
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}
