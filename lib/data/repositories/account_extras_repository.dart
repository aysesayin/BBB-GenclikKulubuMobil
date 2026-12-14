import '../../core/network/api_result.dart';
import '../models/profile/account_extras.dart';
import '../services/live/live_account_extra_service.dart';

/// Karne, bağlı giriş yöntemleri ve nitelik başvuruları. Yalnız canlıda kayıtlıdır; mock tasarımda karşılığı yok
/// (menü satırları ve Ayarlar bölümü canlı dışında çizilmez).
abstract interface class AccountExtrasRepository {
  Future<ApiResult<ReportCard>> reportCard();

  Future<ApiResult<List<LoginLink>>> loginLinks();

  Future<ApiResult<void>> removeLoginLink(String id);

  Future<ApiResult<QualificationList>> qualifications({String? childId});

  /// Başarıda başvurunun kimliği döner.
  Future<ApiResult<String>> applyQualification({
    required String type,
    required Map<String, String> detail,
    required List<QualificationDocument> documents,
    required String key,
    String? childId,
  });

  Future<ApiResult<void>> withdrawQualification(String id, {required String key, String? childId});
}

class AccountExtrasRepositoryImpl implements AccountExtrasRepository {
  AccountExtrasRepositoryImpl(this._service);

  final LiveAccountExtraService _service;

  @override
  Future<ApiResult<ReportCard>> reportCard() => _service.reportCard();

  @override
  Future<ApiResult<List<LoginLink>>> loginLinks() => _service.loginLinks();

  @override
  Future<ApiResult<void>> removeLoginLink(String id) => _service.removeLoginLink(id);

  @override
  Future<ApiResult<QualificationList>> qualifications({String? childId}) => _service.qualifications(childId: childId);

  @override
  Future<ApiResult<String>> applyQualification({
    required String type,
    required Map<String, String> detail,
    required List<QualificationDocument> documents,
    required String key,
    String? childId,
  }) => _service.applyQualification(type: type, detail: detail, documents: documents, key: key, childId: childId);

  @override
  Future<ApiResult<void>> withdrawQualification(String id, {required String key, String? childId}) =>
      _service.withdrawQualification(id, key: key, childId: childId);
}
