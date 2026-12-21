import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_management.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_management_repository.dart';

final testNow = DateTime.utc(2026, 12, 22, 10);

const notFoundError = NotFoundException(code: ChildProfileCodes.notFound);

final freshDevice = ChildLinkedDevice(
  sessionId: 'o-1',
  deviceType: 'ANDROID',
  deviceName: 'Redmi Note 13',
  lastUsed: DateTime.utc(2026, 12, 21, 18),
);

/// 7 günden eski: "Uzun süredir kullanılmıyor".
final staleDevice = ChildLinkedDevice(
  sessionId: 'o-2',
  deviceType: 'IOS',
  deviceName: 'iPad',
  lastUsed: DateTime.utc(2026, 10, 1, 8),
);

ChildPendingSignOut pendingRequest({String id = 'i-1', Duration left = const Duration(minutes: 2, seconds: 5)}) =>
    ChildPendingSignOut(id: id, code: '482913', sessionId: 'o-1', deviceName: 'Redmi Note 13', expiresAt: testNow.add(left));

ChildPermissionSettings testAccess({bool pinSet = false}) => ChildPermissionSettings(
  permissions: const [
    ChildPermissionSetting(permission: ChildPermission.game, enabled: true, byDefault: true),
    ChildPermissionSetting(permission: ChildPermission.buan, enabled: true, parentSetting: true, byDefault: true),
    ChildPermissionSetting(permission: ChildPermission.opportunity, enabled: false, parentSetting: false, byDefault: true),
    ChildPermissionSetting(permission: ChildPermission.gift, enabled: false, institutionAllows: false),
  ],
  pinSet: pinSet,
  deviceLimit: 3,
  lastChangedBy: 'v-2',
  lastChangedAt: DateTime.utc(2026, 12, 20, 16, 30),
);

ChildSummary testSummary({int pending = 1, ChildPermissionSettings? access, List<ChildLinkedDevice>? devices}) => ChildSummary(
  id: 'c-1',
  name: 'Deniz',
  age: 9,
  lastLogin: DateTime.utc(2026, 12, 21, 18),
  devices: devices ?? [freshDevice, staleDevice],
  deviceLimit: 3,
  access: access ?? testAccess(),
  buan: const ChildBuanSummary(totalEarned: 1240, levelName: 'Kaşif', giftCount: 2),
  recentOpportunities: [ChildOpportunityClaim(title: 'Sinema indirimi', partnerName: 'Ortak', claimedAt: DateTime.utc(2026, 12, 18))],
  openApplications: 2,
  pendingSignOutRequests: pending,
);

/// Elle yönetilen sahte depo: her çağrı sayılır/kaydedilir; yanıtlar kuyruktan (boşsa varsayılan).
class FakeChildManagementRepository implements ChildManagementRepository {
  final summaries = <ApiResult<ChildSummary>>[];
  final deviceLists = <ApiResult<List<ChildLinkedDevice>>>[];
  final requestLists = <ApiResult<List<ChildPendingSignOut>>>[];
  final accesses = <ApiResult<ChildPermissionSettings>>[];
  final removals = <ApiResult<void>>[];
  final approvals = <ApiResult<void>>[];
  final updates = <ApiResult<ChildPermissionSettings>>[];
  final pins = <ApiResult<void>>[];

  /// Varsayılan yanıtlar (kuyruk boşken).
  List<ChildLinkedDevice> devicesNow = [freshDevice, staleDevice];
  List<ChildPendingSignOut> requestsNow = [pendingRequest()];
  ChildPermissionSettings accessNow = testAccess();

  int summaryCalls = 0, deviceCalls = 0, requestCalls = 0, accessCalls = 0;
  final removeCalls = <String>[];
  final approveCalls = <String>[];
  final updateCalls = <Map<ChildPermission, bool>>[];
  final pinCalls = <String>[];

  /// Verilirse `updatePermissions` bu tamamlanana kadar bekler.
  Completer<void>? updateGate;

  @override
  Future<ApiResult<ChildSummary>> summary(String childId) async {
    summaryCalls++;
    return summaries.isEmpty
        ? Success(testSummary(pending: requestsNow.length, access: accessNow, devices: devicesNow))
        : summaries.removeAt(0);
  }

  @override
  Future<ApiResult<List<ChildLinkedDevice>>> devices(String childId) async {
    deviceCalls++;
    return deviceLists.isEmpty ? Success(devicesNow) : deviceLists.removeAt(0);
  }

  @override
  Future<ApiResult<List<ChildPendingSignOut>>> signOutRequests(String childId) async {
    requestCalls++;
    return requestLists.isEmpty ? Success(requestsNow) : requestLists.removeAt(0);
  }

  @override
  Future<ApiResult<ChildPermissionSettings>> permissions(String childId) async {
    accessCalls++;
    return accesses.isEmpty ? Success(accessNow) : accesses.removeAt(0);
  }

  @override
  Future<ApiResult<void>> removeDevice(String childId, String sessionId) async {
    removeCalls.add(sessionId);
    final r = removals.isEmpty ? const Success<void>(null) : removals.removeAt(0);
    if (r is Success) devicesNow = [...devicesNow.where((d) => d.sessionId != sessionId)];
    return r;
  }

  @override
  Future<ApiResult<void>> approveSignOut(String childId, String requestId) async {
    approveCalls.add(requestId);
    final r = approvals.isEmpty ? const Success<void>(null) : approvals.removeAt(0);
    if (r is Success) requestsNow = [...requestsNow.where((q) => q.id != requestId)];
    return r;
  }

  @override
  Future<ApiResult<ChildPermissionSettings>> updatePermissions(String childId, Map<ChildPermission, bool> changes) async {
    updateCalls.add(changes);
    await updateGate?.future;
    if (updates.isNotEmpty) return updates.removeAt(0);
    for (final MapEntry(:key, :value) in changes.entries) {
      accessNow = accessNow.replace(accessNow.of(key)!.withValue(value));
    }
    return Success(accessNow);
  }

  @override
  Future<ApiResult<void>> setPin(String childId, String pin) async {
    pinCalls.add(pin);
    final r = pins.isEmpty ? const Success<void>(null) : pins.removeAt(0);
    if (r is Success) accessNow = accessNow.copyWith(pinSet: true);
    return r;
  }
}
