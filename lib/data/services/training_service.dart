import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/training/athlete_dues.dart';
import '../models/training/training_branch.dart';
import 'live/mappers/training_mappers.dart';

/// Uzak veri kaynağı: antrenman branşları ve Profil › Aidatlarım.
///
/// Mock ve canlı aynı gövdeyi döner; yalnız yollar farklıdır ([LiveTrainingService]).
class TrainingService {
  TrainingService(this._client);

  final DioClient _client;

  String get branchesPath => ApiEndpoints.trainingBranches;
  String branchPath(String slug) => ApiEndpoints.trainingBranch(slug);
  String get duesPath => ApiEndpoints.dues;
  String get duesPaymentsPath => ApiEndpoints.duesPayments;

  Future<ApiResult<List<TrainingBranch>>> branches() => _client.get(
        branchesPath,
        parse: (d) => Json.list(d, TrainingMappers.branch).where((b) => b.slug.isNotEmpty).toList(),
        cacheKey: 'training.branches',
      );

  Future<ApiResult<TrainingBranchDetail>> branch(String slug) => _client.get(
        branchPath(slug),
        parse: (d) => TrainingMappers.detail(Json.map(d)),
        cacheKey: 'training.branch.$slug',
      );

  /// Oturumdaki kişinin ve çocuklarının sporcu kayıtları; kayıt yoksa boş liste. Borç bilgisi önbelleğe alınmaz.
  Future<ApiResult<List<AthleteDues>>> dues() => _client.get(duesPath, parse: (d) => Json.list(d, TrainingMappers.athlete));

  Future<ApiResult<List<DuesPayment>>> duesPayments() =>
      _client.get(duesPaymentsPath, parse: (d) => Json.list(d, TrainingMappers.payment));
}
