import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../models/projects/project.dart';

/// Projeler (canlıda `LiveProjectService`). Mock sözleşmesinde proje yok: liste boş, sayfa bulunamaz → ana sayfadaki
/// Projeler bölümü ve Havuzlar'daki şerit çizilmez.
class ProjectService {
  const ProjectService();

  /// Etkin projeler, panel sırasıyla.
  Future<ApiResult<List<ProjectSummary>>> projects() async => const Success([]);

  /// Proje sayfası: üst bilgi + bütün programlar. Proje etkin değilse ya da adres bilinmiyorsa [NotFoundException].
  Future<ApiResult<ProjectPage>> page(String slug) async => const Failure(NotFoundException());

  /// [branch] branşında (`sporDali`, ör. `yuzme`) programı olan projeler, o branştaki program ve tesis sayısıyla.
  Future<ApiResult<List<ProjectHighlight>>> highlights({required String branch}) async => const Success([]);
}
