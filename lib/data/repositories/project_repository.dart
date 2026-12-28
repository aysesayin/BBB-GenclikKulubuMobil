import '../../core/network/api_result.dart';
import '../models/projects/project.dart';
import '../services/project_service.dart';

/// Projeler: ana sayfadaki Projeler bölümü, proje sayfası ve hizmet ekranlarındaki proje şeridi.
abstract interface class ProjectRepository {
  Future<ApiResult<List<ProjectSummary>>> projects();
  Future<ApiResult<ProjectPage>> page(String slug);
  Future<ApiResult<List<ProjectHighlight>>> highlights({required String branch});
}

class ProjectRepositoryImpl implements ProjectRepository {
  ProjectRepositoryImpl(this._service);

  final ProjectService _service;

  @override
  Future<ApiResult<List<ProjectSummary>>> projects() => _service.projects();

  @override
  Future<ApiResult<ProjectPage>> page(String slug) => _service.page(slug);

  @override
  Future<ApiResult<List<ProjectHighlight>>> highlights({required String branch}) => _service.highlights(branch: branch);
}
