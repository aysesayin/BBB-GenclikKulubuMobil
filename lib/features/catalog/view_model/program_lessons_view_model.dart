import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/catalog_repository.dart';

/// Program / etkinlik detayındaki "Dersler" bölümü (`programlar/{id}/dersler`): bugünden itibaren dersler, önce
/// [collapsedCount] satır; "Tümünü göster" listeyi açar. Geçmiş ders yoksa ve gelecek ders de yoksa bölüm çizilmez.
class ProgramLessonsViewModel extends LoadableViewModel<List<ProgramLesson>> {
  ProgramLessonsViewModel(this._repo, this.programId, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final CatalogRepository _repo;
  final String programId;
  final DateTime Function() _now;

  static const collapsedCount = 4;

  bool _expanded = false;
  bool get expanded => _expanded;

  @override
  Object? get memoKey => programId;

  @override
  Future<ApiResult<List<ProgramLesson>>> fetch() async {
    final r = await _repo.lessons(programId);
    return r.map(_upcoming);
  }

  @override
  bool isEmpty(List<ProgramLesson> data) => data.isEmpty;

  /// Bitmemiş dersler (bugün ve sonrası), başlangıca göre.
  List<ProgramLesson> _upcoming(List<ProgramLesson> all) {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    return [for (final l in all) if (!l.endsAt.isBefore(today)) l]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  List<ProgramLesson> get all => state.dataOrNull ?? const [];

  List<ProgramLesson> get visible => _expanded ? all : all.take(collapsedCount).toList();

  /// Gizli ders sayısı (0 = düğme yok).
  int get hiddenCount => _expanded ? 0 : (all.length - collapsedCount).clamp(0, all.length);

  bool get canToggle => all.length > collapsedCount;

  void toggle() {
    if (!canToggle) return;
    _expanded = !_expanded;
    notify();
  }
}
