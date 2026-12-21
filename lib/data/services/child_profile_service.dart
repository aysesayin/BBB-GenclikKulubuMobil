import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/child_profile_codes.dart';
import '../../core/network/dio_client.dart';
import '../models/profile/child_access.dart';
import '../models/profile/child_sign_out.dart';
import 'child_link_service.dart' show MockChildSession;
import 'live/mappers/child_access_mapper.dart';

/// Uzak veri kaynağı: çocuk profili (B1: oturumun erişimi; B2: çocuğun çıkışı). Canlısı `LiveChildProfileService`.
///
/// Mock: `users.me.access.json` yetişkindir. Çocuk oturumunu denemek için derleme
/// `--dart-define=BACKEND=mock --dart-define=CHILD_MOCK=true` ile açılır: `users.me.access-child.json` okunur
/// (veli bağlamış çocuk; OYUN ve BUAN açık, FIRSAT ve HEDIYE kapalı, çıkış onaylı, PIN tanımlı). Mock fixture'ı
/// sözleşme alan adlarını taşır.
///
/// Çıkış uçları mock'ta bellekte çalışır ([MockChildSignOut]; durum makinesi JSON dosyasıyla anlatılamaz).
class ChildProfileService {
  ChildProfileService(this._client, {bool? childMock, MockChildSignOut? signOutMock})
    : _childMock = childMock ?? const bool.fromEnvironment('CHILD_MOCK'),
      _signOut = signOutMock ?? MockChildSignOut();

  final DioClient _client;
  final bool _childMock;
  final MockChildSignOut _signOut;

  Future<ApiResult<ChildAccess>> access() => _client.get(
    // B3: mock'ta kodla/atamayla açılan çocuk oturumu da çocuk fixture'ını okur.
    _childMock || MockChildSession.active ? ApiEndpoints.meAccessChild : ApiEndpoints.meAccess,
    parse: (d) => ChildAccessMapper.fromJson(Json.map(d)),
  );

  /// `POST cocuk-oturumu/cikis {refreshToken, pin}` → 204: oturum sunucuda kapandı.
  Future<ApiResult<void>> signOutWithPin({required String refreshToken, required String pin}) => _signOut.pin(pin);

  /// `POST cocuk-oturumu/cikis-istegi {refreshToken}` → bekleyen istek (aynı cihaz yeniden isterse aynısı).
  Future<ApiResult<ChildSignOutRequest>> requestSignOut({required String refreshToken}) => _signOut.request();

  /// `GET cocuk-oturumu/cikis-istegi/{istekId}`.
  Future<ApiResult<ChildSignOutRequest>> signOutRequestStatus(String requestId) => _signOut.status(requestId);

  /// `POST cocuk-oturumu/cikis-istegi/{istekId}/kod {refreshToken, kod}` → 204.
  Future<ApiResult<void>> signOutWithCode({required String requestId, required String refreshToken, required String code}) =>
      _signOut.code(requestId, code);
}

/// Mock çıkış sunucusu (fixture'lar):
/// - PIN [okPin] → çıkış; [lockedPin] → hemen 15 dk kilit; başka PIN → `pin_hatali` + `kalanDeneme` (5 yanlışta kilit).
///   [pinSet] false → `pin_tanimsiz`.
/// - "Velimden iste": istek [requestLifetime] geçerli, aynı istek döner; [approveAfterPolls] yoklamadan sonra
///   `ONAYLANDI`. Kod [okCode] → çıkış; yanlış kod `kod_gecersiz`, 5 yanlışta istek yanar (404 `cikis_istegi_yok`).
class MockChildSignOut {
  MockChildSignOut({
    this.pinSet = true,
    this.approveAfterPolls = 3,
    Duration? latency,
    DateTime Function()? clock,
  }) : _latency = latency,
       _clock = clock ?? (() => DateTime.now().toUtc());

  static const okPin = '2580';
  static const lockedPin = '0000';
  static const okCode = '123456';
  static const maxTries = 5;
  static const lockFor = Duration(minutes: 15);
  static const requestLifetime = Duration(minutes: 10);

  final bool pinSet;
  final int approveAfterPolls;
  final Duration? _latency;
  final DateTime Function() _clock;

  int _pinTries = maxTries;
  DateTime? _lockedUntil;
  ChildSignOutRequest? _request;
  int _polls = 0;
  int _codeTries = maxTries;

  Future<void> _wait() => Future<void>.delayed(_latency ?? ApiConfig.mockLatency);

  Future<ApiResult<void>> pin(String pin) async {
    await _wait();
    final now = _clock();
    if (!pinSet) return const Failure(ValidationException(code: ChildProfileCodes.pinNotSet));
    final locked = _lockedUntil;
    if (locked != null && now.isBefore(locked)) return Failure(_lockedError(locked));
    if (pin == lockedPin) return Failure(_lockedError(_lockedUntil = now.add(lockFor)));
    if (pin == okPin) {
      _reset();
      return const Success(null);
    }
    _pinTries--;
    if (_pinTries <= 0) {
      _pinTries = maxTries;
      return Failure(_lockedError(_lockedUntil = now.add(lockFor)));
    }
    return Failure(
      ValidationException(code: ChildProfileCodes.pinWrong, extras: {ChildProfileCodes.remainingAttemptsExtra: _pinTries}),
    );
  }

  static ValidationException _lockedError(DateTime until) => ValidationException(
    code: ChildProfileCodes.pinLocked,
    extras: {ChildProfileCodes.lockedUntilExtra: until.toUtc().toIso8601String()},
  );

  Future<ApiResult<ChildSignOutRequest>> request() async {
    await _wait();
    final current = _current();
    if (current != null && current.status == ChildSignOutRequestStatus.pending) return Success(current);
    _polls = 0;
    _codeTries = maxTries;
    return Success(
      _request = ChildSignOutRequest(
        id: 'mock-cikis-${_clock().millisecondsSinceEpoch}',
        status: ChildSignOutRequestStatus.pending,
        expiresAt: _clock().add(requestLifetime),
      ),
    );
  }

  Future<ApiResult<ChildSignOutRequest>> status(String id) async {
    await _wait();
    final current = _current();
    if (current == null || current.id != id) return const Failure(NotFoundException(code: ChildProfileCodes.logoutRequestMissing));
    if (current.status == ChildSignOutRequestStatus.pending && ++_polls >= approveAfterPolls) {
      final approved = ChildSignOutRequest(id: id, status: ChildSignOutRequestStatus.approved, expiresAt: current.expiresAt);
      _reset();
      return Success(approved);
    }
    return Success(current);
  }

  Future<ApiResult<void>> code(String id, String code) async {
    await _wait();
    final current = _current();
    if (current == null || current.id != id || current.status != ChildSignOutRequestStatus.pending) {
      return const Failure(NotFoundException(code: ChildProfileCodes.logoutRequestMissing));
    }
    if (code == okCode) {
      _reset();
      return const Success(null);
    }
    if (--_codeTries <= 0) {
      _request = null;
      return const Failure(NotFoundException(code: ChildProfileCodes.logoutRequestMissing));
    }
    return const Failure(ValidationException(code: ChildProfileCodes.codeInvalid));
  }

  /// Süresi geçmiş bekleyen istek `SURESI_DOLDU` olur.
  ChildSignOutRequest? _current() {
    final r = _request;
    if (r == null || r.status != ChildSignOutRequestStatus.pending || _clock().isBefore(r.expiresAt)) return r;
    return _request = ChildSignOutRequest(id: r.id, status: ChildSignOutRequestStatus.expired, expiresAt: r.expiresAt);
  }

  /// Çıkış oldu: sonraki oturum baştan başlar.
  void _reset() {
    MockChildSession.active = false; // B3: kodla/atamayla açılmış mock çocuk oturumu kapandı
    _pinTries = maxTries;
    _lockedUntil = null;
    _request = null;
    _polls = 0;
    _codeTries = maxTries;
  }
}
