import '../../../core/network/api_endpoints.dart';
import '../training_service.dart';

/// Canlı antrenman branşları ve aidatlar (web `/branslar`, `hesabim/aidatlar`):
/// - `GET antrenman/branslar`, `GET antrenman/branslar/{slug}` (herkese açık; yayında değilse 404)
/// - `GET aidatlarim`, `GET aidatlarim/odemeler` (oturumla)
/// - `GET antrenman/onay-bekleyenler`, `POST …/{sporcuId}/kabul`, `POST …/{sporcuId}/reddet` (GK-038; yalnız yetişkin)
class LiveTrainingService extends TrainingService {
  LiveTrainingService(super.live);

  @override
  String get branchesPath => LiveEndpoints.trainingBranches;
  @override
  String branchPath(String slug) => LiveEndpoints.trainingBranch(slug);
  @override
  String get duesPath => LiveEndpoints.dues;
  @override
  String get duesPaymentsPath => LiveEndpoints.duesPayments;
  @override
  String get approvalsPath => LiveEndpoints.trainingApprovals;
  @override
  String acceptPath(String athleteId) => LiveEndpoints.trainingApprovalAccept(athleteId);
  @override
  String rejectPath(String athleteId) => LiveEndpoints.trainingApprovalReject(athleteId);
}
