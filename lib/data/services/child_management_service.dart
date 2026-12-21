import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/child_profile_codes.dart';
import '../../core/network/dio_client.dart';
import '../models/profile/child_access.dart';
import '../models/profile/child_link.dart';
import '../models/profile/child_management.dart';
import 'live/mappers/child_management_mapper.dart';

/// Velinin çocuk yönetimi uzak veri kaynağı (sözleşme `mobil-cocuk-profili.md` §6; veli token'ı). Canlısı
/// `LiveChildManagementService`.
///
/// Mock: okuma fixture'ları `assets/mock/users.me.children._.{summary,devices,sign-out-requests,access}.json`
/// (izinlerden HEDIYE `kurumAcik: false`). Cihaz kaldırma, istek onayı, izin ve PIN değişikliği bellekte çalışır
/// ([MockChildManagement]); özet o andaki cihaz, istek ve erişimle yamalanır.
class ChildManagementService {
  ChildManagementService(DioClient client, {MockChildManagement? mock}) : _mock = mock ?? MockChildManagement(client);

  final MockChildManagement _mock;

  /// `GET cocuklar/{id}/ozet`.
  Future<ApiResult<ChildSummary>> summary(String childId) => _mock.summary(childId);

  /// `GET cocuklar/{id}/oturumlar`.
  Future<ApiResult<List<ChildLinkedDevice>>> devices(String childId) => _mock.devices(childId);

  /// `DELETE cocuklar/{id}/oturumlar/{oturumId}` → 204.
  Future<ApiResult<void>> removeDevice(String childId, String sessionId) => _mock.removeDevice(childId, sessionId);

  /// `GET cocuklar/{id}/cikis-istekleri`.
  Future<ApiResult<List<ChildPendingSignOut>>> signOutRequests(String childId) => _mock.requests(childId);

  /// `POST cocuklar/{id}/cikis-istekleri/{istekId}/onayla` → 204.
  Future<ApiResult<void>> approveSignOut(String childId, String requestId) => _mock.approve(childId, requestId);

  /// `GET cocuklar/{id}/erisim`.
  Future<ApiResult<ChildPermissionSettings>> permissions(String childId) => _mock.access(childId);

  /// `PUT cocuklar/{id}/erisim {izinler: {X: bool}}` → güncel erişim. Gönderilmeyen izne dokunulmaz.
  Future<ApiResult<ChildPermissionSettings>> updatePermissions(String childId, Map<String, bool> changes) =>
      _mock.update(childId, changes);

  /// `PUT cocuklar/{id}/pin {pin}` → 204.
  Future<ApiResult<void>> setPin(String childId, String pin) => _mock.pin(childId, pin);
}

/// Mock veli yönetimi: ilk okumada fixture'lar yüklenir, sonra değişiklikler bellekte tutulur (çocuk başına).
/// - Çıkış isteklerinin süresi fixture'dan değil okunduğu andan sayılır (geri sayım denenebilsin: 10 ve 4 dakika).
/// - İstek onaylanınca istek ve o oturumun cihazı listeden düşer.
/// - PIN: 4–6 rakam; aynı rakamlar ya da ardışık dizi 400 `cocuk.pin_gecersiz`.
/// - Bilinmeyen izin adı 400 `cocuk.izin_gecersiz`; `kurumAcik: false` izin açılsa da kapalı kalır.
class MockChildManagement {
  MockChildManagement(this._client, {Duration? latency, DateTime Function()? clock})
    : _latency = latency,
      _clock = clock ?? (() => DateTime.now().toUtc());

  final DioClient _client;
  final Duration? _latency;
  final DateTime Function() _clock;

  final _devices = <String, List<ChildLinkedDevice>>{};
  final _requests = <String, List<ChildPendingSignOut>>{};
  final _access = <String, ChildPermissionSettings>{};

  static const requestLifetimes = [Duration(minutes: 10), Duration(minutes: 4)];

  Future<void> _wait() => Future<void>.delayed(_latency ?? ApiConfig.mockLatency);

  Future<ApiResult<ChildSummary>> summary(String id) async {
    final r = await _client.get(ApiEndpoints.childSummary(id), parse: (d) => ChildManagementMapper.summary(Json.map(d)));
    if (r case Failure(:final error)) return Failure(error);
    final devices = await this.devices(id), requests = await this.requests(id), access = await this.access(id);
    return Success(
      r.dataOrNull!.copyWith(
        devices: devices.dataOrNull,
        access: access.dataOrNull,
        pendingSignOutRequests: requests.dataOrNull?.length,
      ),
    );
  }

  Future<ApiResult<List<ChildLinkedDevice>>> devices(String id) async {
    if (_devices[id] case final list?) {
      await _wait();
      return Success(List.unmodifiable(list));
    }
    final r = await _client.get(ApiEndpoints.childDevices(id), parse: ChildManagementMapper.devices);
    if (r case Success(:final data)) _devices[id] = [...data];
    return r;
  }

  Future<ApiResult<void>> removeDevice(String id, String sessionId) async {
    await devices(id);
    _devices[id]?.removeWhere((d) => d.sessionId == sessionId);
    _requests[id]?.removeWhere((q) => q.sessionId == sessionId);
    return const Success(null);
  }

  Future<ApiResult<List<ChildPendingSignOut>>> requests(String id) async {
    if (_requests[id] case final list?) {
      await _wait();
      final now = _clock();
      list.removeWhere((q) => !now.isBefore(q.expiresAt));
      return Success(List.unmodifiable(list));
    }
    final r = await _client.get(ApiEndpoints.childSignOutRequests(id), parse: ChildManagementMapper.signOutRequests);
    if (r case Failure(:final error)) return Failure(error);
    final now = _clock();
    final rows = r.dataOrNull!;
    final list = [
      for (var i = 0; i < rows.length; i++)
        ChildPendingSignOut(
          id: rows[i].id,
          code: rows[i].code,
          sessionId: rows[i].sessionId,
          deviceName: rows[i].deviceName,
          createdAt: now,
          expiresAt: now.add(requestLifetimes[i % requestLifetimes.length]),
        ),
    ];
    _requests[id] = list;
    return Success(List.unmodifiable(list));
  }

  Future<ApiResult<void>> approve(String id, String requestId) async {
    await requests(id);
    final list = _requests[id] ?? [];
    final i = list.indexWhere((q) => q.id == requestId);
    if (i < 0) return const Failure(NotFoundException(code: ChildProfileCodes.logoutRequestMissing));
    final request = list.removeAt(i);
    _devices[id]?.removeWhere((d) => d.sessionId == request.sessionId);
    return const Success(null);
  }

  Future<ApiResult<ChildPermissionSettings>> access(String id) async {
    if (_access[id] case final a?) {
      await _wait();
      return Success(a);
    }
    final r = await _client.get(ApiEndpoints.childPermissions(id), parse: (d) => ChildManagementMapper.access(Json.map(d)));
    if (r case Success(:final data)) _access[id] = data;
    return r;
  }

  Future<ApiResult<ChildPermissionSettings>> update(String id, Map<String, bool> changes) async {
    final current = await access(id);
    if (current case Failure(:final error)) return Failure(error);
    var a = current.dataOrNull!;
    for (final MapEntry(:key, :value) in changes.entries) {
      final p = ChildPermission.parse(key);
      final row = p == null ? null : a.of(p);
      if (row == null) return const Failure(ValidationException(code: ChildProfileCodes.permissionInvalid));
      a = a.replace(row.withValue(value));
    }
    a = ChildPermissionSettings(
      permissions: a.permissions,
      pinSet: a.pinSet,
      deviceLimit: a.deviceLimit,
      lastChangedBy: 'mock-veli',
      lastChangedAt: _clock(),
    );
    _access[id] = a;
    return Success(a);
  }

  Future<ApiResult<void>> pin(String id, String pin) async {
    final current = await access(id);
    if (current case Failure(:final error)) return Failure(error);
    if (isWeakPin(pin)) return const Failure(ValidationException(code: ChildProfileCodes.pinInvalid));
    _access[id] = current.dataOrNull!.copyWith(pinSet: true);
    return const Success(null);
  }

  /// Sunucunun kuralı (mock için): 4–6 rakam değilse, hepsi aynıysa ya da artan/azalan ardışıksa zayıf.
  static bool isWeakPin(String pin) {
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) return true;
    final d = pin.codeUnits;
    bool step(int s) {
      for (var i = 1; i < d.length; i++) {
        if (d[i] - d[i - 1] != s) return false;
      }
      return true;
    }

    return step(0) || step(1) || step(-1);
  }
}
