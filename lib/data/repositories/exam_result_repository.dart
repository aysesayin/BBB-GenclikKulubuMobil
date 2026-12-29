import '../../core/network/api_result.dart';
import '../models/profile/exam_result.dart';
import '../services/live/live_exam_result_service.dart';

/// Sınav sonuçlarım. Yalnız canlıda kayıtlıdır (mock tasarımda karşılığı yok; menü satırı canlı dışında çizilmez).
abstract interface class ExamResultRepository {
  Future<ApiResult<List<ExamResult>>> results();

  Future<ApiResult<ExamResultDetail>> detail(String id);

  /// Kısa ömürlü rapor adresi; saklanmaz.
  Future<ApiResult<Uri>> reportUrl(String id);
}

class ExamResultRepositoryImpl implements ExamResultRepository {
  ExamResultRepositoryImpl(this._service);

  final LiveExamResultService _service;

  @override
  Future<ApiResult<List<ExamResult>>> results() => _service.results();

  @override
  Future<ApiResult<ExamResultDetail>> detail(String id) => _service.detail(id);

  @override
  Future<ApiResult<Uri>> reportUrl(String id) => _service.reportUrl(id);
}
