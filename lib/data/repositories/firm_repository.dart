import 'package:flutter/foundation.dart';

import '../../core/network/api_result.dart';
import '../models/firm/firm.dart';
import '../services/firm_service.dart';

/// Firma paneli. [memberships] kişinin yetkilisi olduğu firmalar: Profil menüsündeki giriş buna bakar; davet kabul
/// edilince yenilenir, oturumdaki kullanıcı değişince silinir.
abstract interface class FirmRepository {
  ValueListenable<List<FirmSummary>> get memberships;

  Future<ApiResult<List<FirmSummary>>> loadMemberships();
  Future<ApiResult<FirmPanel>> panel(String firmId);
  Future<ApiResult<FirmQr>> qr(String firmId, String offerId);
  Future<ApiResult<List<FirmUsage>>> usages(String firmId);
  Future<ApiResult<FirmCodeCheck>> verifyLegacyCode(String firmId, {required String code, String? offerId});
  Future<ApiResult<FirmCodeCheck>> useLegacyCode(String firmId, {required String code, String? offerId});
  Future<ApiResult<FirmInvite>> inviteInfo(String code);

  /// Daveti kabul eder; yanıt yeni firmadır.
  Future<ApiResult<FirmSummary>> acceptInvite(String code);
}

class FirmRepositoryImpl implements FirmRepository {
  FirmRepositoryImpl(this._service, {Listenable? session, String? Function()? userId}) : _userId = userId ?? _noUser {
    _owner = _userId();
    session?.addListener(_onSession);
  }

  final FirmService _service;
  final String? Function() _userId;
  final ValueNotifier<List<FirmSummary>> _memberships = ValueNotifier(const []);
  String? _owner;

  static String? _noUser() => null;

  void _onSession() {
    final id = _userId();
    if (id == _owner) return;
    _owner = id;
    _memberships.value = const [];
  }

  @override
  ValueListenable<List<FirmSummary>> get memberships => _memberships;

  @override
  Future<ApiResult<List<FirmSummary>>> loadMemberships() async {
    final owner = _owner;
    final r = await _service.memberships();
    if (r case Success(:final data) when owner == _owner) _memberships.value = List.unmodifiable(data);
    return r;
  }

  @override
  Future<ApiResult<FirmPanel>> panel(String firmId) => _service.panel(firmId);

  @override
  Future<ApiResult<FirmQr>> qr(String firmId, String offerId) => _service.qr(firmId, offerId);

  @override
  Future<ApiResult<List<FirmUsage>>> usages(String firmId) => _service.usages(firmId);

  @override
  Future<ApiResult<FirmCodeCheck>> verifyLegacyCode(String firmId, {required String code, String? offerId}) =>
      _service.verifyLegacyCode(firmId, code: code, offerId: offerId);

  @override
  Future<ApiResult<FirmCodeCheck>> useLegacyCode(String firmId, {required String code, String? offerId}) =>
      _service.useLegacyCode(firmId, code: code, offerId: offerId);

  @override
  Future<ApiResult<FirmInvite>> inviteInfo(String code) => _service.inviteInfo(code);

  @override
  Future<ApiResult<FirmSummary>> acceptInvite(String code) async {
    final r = await _service.acceptInvite(code);
    if (r is Success) await loadMemberships();
    return r;
  }
}
