import '../../core/network/api_result.dart';
import '../models/profile/consent.dart';
import '../services/consent_service.dart';

abstract interface class ConsentRepository {
  /// [programId]: başvurudan açıldıysa programın kurumunun metin seti (proje kararı 0015). [institutionId]: program
  /// yoksa o kurumun seti (antrenman kaydı onayı, GK-038: aidatın gelir sahibi kurum).
  Future<ApiResult<List<ConsentStatus>>> consents({String? programId, String? institutionId});
  Future<ApiResult<ConsentApproveResult>> approve(List<String> textIds, {String? programId, String? institutionId});
  Future<ApiResult<Uri>> documentUrl(String documentId, {bool inline = true});
}

class ConsentRepositoryImpl implements ConsentRepository {
  ConsentRepositoryImpl(this._service);

  final ConsentService _service;

  @override
  Future<ApiResult<List<ConsentStatus>>> consents({String? programId, String? institutionId}) =>
      _service.consents(programId: programId, institutionId: institutionId);

  @override
  Future<ApiResult<ConsentApproveResult>> approve(List<String> textIds, {String? programId, String? institutionId}) =>
      _service.approve(textIds, programId: programId, institutionId: institutionId);

  @override
  Future<ApiResult<Uri>> documentUrl(String documentId, {bool inline = true}) => _service.documentUrl(documentId, inline: inline);
}
