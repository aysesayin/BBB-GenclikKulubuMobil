import '../../core/network/api_result.dart';
import '../models/training/athlete_dues.dart';
import '../models/training/training_approval.dart';
import '../models/training/training_branch.dart';
import '../services/training_service.dart';

/// Antrenman branşları ve aidatlar.
abstract interface class TrainingRepository {
  Future<ApiResult<List<TrainingBranch>>> branches();
  Future<ApiResult<TrainingBranchDetail>> branch(String slug);
  Future<ApiResult<List<AthleteDues>>> dues();
  Future<ApiResult<List<DuesPayment>>> duesPayments();

  /// Eğitmenin eklediği, kabulü bekleyen kayıtlar (GK-038). Çocuk oturumunda istenmez (403 `cocuk.veli_gerekli`).
  Future<ApiResult<List<TrainingApproval>>> approvals();
  Future<ApiResult<void>> acceptApproval(String athleteId);
  Future<ApiResult<void>> rejectApproval(String athleteId);
}

class TrainingRepositoryImpl implements TrainingRepository {
  TrainingRepositoryImpl(this._service);

  final TrainingService _service;

  @override
  Future<ApiResult<List<TrainingBranch>>> branches() => _service.branches();

  @override
  Future<ApiResult<TrainingBranchDetail>> branch(String slug) => _service.branch(slug);

  @override
  Future<ApiResult<List<AthleteDues>>> dues() => _service.dues();

  @override
  Future<ApiResult<List<DuesPayment>>> duesPayments() => _service.duesPayments();

  @override
  Future<ApiResult<List<TrainingApproval>>> approvals() => _service.approvals();

  @override
  Future<ApiResult<void>> acceptApproval(String athleteId) => _service.accept(athleteId);

  @override
  Future<ApiResult<void>> rejectApproval(String athleteId) => _service.reject(athleteId);
}
