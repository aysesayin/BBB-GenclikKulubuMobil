import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/projects/project.dart';
import '../../../data/repositories/project_repository.dart';

/// Proje sayfası: üst bilgi, tesis süzgeci (sitedeki gibi tesis kartına basınca o tesisin programları; aynı tesise ya
/// da "Tümü"ne basınca süzgeç kalkar) ve programlar.
class ProjectViewModel extends LoadableViewModel<ProjectPage> {
  ProjectViewModel(this._repo, this.slug, {String? facilityId}) : _facilityId = facilityId;

  final ProjectRepository _repo;
  final String slug;

  String? _facilityId;

  /// Seçili tesis; null → hepsi.
  String? get facilityId => _facilityId;

  @override
  Object? get memoKey => slug;

  @override
  Future<ApiResult<ProjectPage>> fetch() => _repo.page(slug);

  /// Seçili tesise yeniden basınca süzgeç kalkar; null → Tümü.
  void selectFacility(String? id) {
    _facilityId = id == null || id == _facilityId ? null : id;
    notify();
  }

  /// Süzgeçteki tesisin programları; tesis projede yoksa (ör. sayfa yenilendi) hepsi.
  List<ProjectProgram> programsOf(ProjectPage page) {
    final id = _facilityId;
    if (id == null || !page.project.facilities.any((f) => f.id == id)) return page.programs;
    return page.programs.where((p) => p.facilityId == id).toList();
  }

  /// Programların hepsi antrenörün seçtiği (uygulamadan kayıt alınmaz): sayfada bir kez açıklanır.
  static bool allInvited(List<ProjectProgram> programs) => programs.isNotEmpty && programs.every((p) => p.item.invited);

  static bool allFree(List<ProjectProgram> programs) => programs.isNotEmpty && programs.every((p) => p.item.isFree);

  /// Bütün programların yaş sınırı aynıysa o sınır; değilse ya da hiç yoksa null.
  static ({int? min, int? max})? commonAge(List<ProjectProgram> programs) {
    if (programs.isEmpty) return null;
    final ages = {for (final p in programs) (p.item.minAge, p.item.maxAge)};
    if (ages.length != 1) return null;
    final (min, max) = ages.first;
    return min == null && max == null ? null : (min: min, max: max);
  }
}
