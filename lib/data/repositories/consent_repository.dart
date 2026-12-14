import '../../core/network/api_result.dart';
import '../models/profile/consent.dart';
import '../services/consent_service.dart';

abstract interface class ConsentRepository {
  /// [programId]: başvurudan açıldıysa programın kurumunun metin seti (proje kararı 0015).
  Future<ApiResult<List<ConsentStatus>>> consents({String? programId});
  Future<ApiResult<ConsentApproveResult>> approve(List<String> textIds, {String? programId});
  Future<ApiResult<Uri>> documentUrl(String documentId, {bool inline = true});
}

class ConsentRepositoryImpl implements ConsentRepository {
  ConsentRepositoryImpl(this._service);

  final ConsentService _service;

  @override
  Future<ApiResult<List<ConsentStatus>>> consents({String? programId}) => _service.consents(programId: programId);

  @override
  Future<ApiResult<ConsentApproveResult>> approve(List<String> textIds, {String? programId}) =>
      _service.approve(textIds, programId: programId);

  @override
  Future<ApiResult<Uri>> documentUrl(String documentId, {bool inline = true}) => _service.documentUrl(documentId, inline: inline);
}
