import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/exam_result.dart';
import '../../../../data/repositories/exam_result_repository.dart';

/// Profil › Sınav Sonuçlarım (`GET sinav-sonuclarim`): kişinin ve çocuklarının yayındaki sonuçları, en yeni önce.
class ExamResultsViewModel extends LoadableViewModel<List<ExamResult>> {
  ExamResultsViewModel(this._repo);

  final ExamResultRepository _repo;

  @override
  Object? get memoKey => '';

  @override
  bool isEmpty(List<ExamResult> data) => data.isEmpty;

  @override
  Future<ApiResult<List<ExamResult>>> fetch() => _repo.results();
}

/// Sonuç ayrıntısı + "Raporu aç". Rapor adresi her dokunuşta yeniden istenir (5 dakika geçerli, saklanmaz).
class ExamResultDetailViewModel extends LoadableViewModel<ExamResultDetail> {
  ExamResultDetailViewModel(this._repo, this.id);

  final ExamResultRepository _repo;
  final String id;

  @override
  Object? get memoKey => id;

  @override
  Future<ApiResult<ExamResultDetail>> fetch() => _repo.detail(id);

  /// Sonuç yayından kalkmış ya da bu hesapla görülemiyor (404).
  bool get notFound => switch (state) {
    ViewError(error: NotFoundException(), cached: null) => true,
    _ => false,
  };

  bool _opening = false;
  bool get openingReport => _opening;

  /// Adres alınamazsa hata döner; arka arkaya dokunuş tek istek yapar (null: zaten sürüyor).
  Future<ApiResult<Uri>?> reportUrl() async {
    if (_opening) return null;
    _opening = true;
    notify();
    final r = await _repo.reportUrl(id);
    _opening = false;
    notify();
    return r;
  }
}
