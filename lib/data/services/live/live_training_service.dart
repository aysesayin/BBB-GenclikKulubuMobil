import '../../../core/network/api_endpoints.dart';
import '../training_service.dart';

/// Canlı antrenman branşları ve aidatlar (web `/branslar`, `hesabim/aidatlar`):
/// - `GET antrenman/branslar`, `GET antrenman/branslar/{slug}` (herkese açık; yayında değilse 404)
/// - `GET aidatlarim`, `GET aidatlarim/odemeler` (oturumla)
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
}
