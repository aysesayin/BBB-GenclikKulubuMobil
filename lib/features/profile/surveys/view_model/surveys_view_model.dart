import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../data/repositories/survey_repository.dart';

/// I · Anketler: katıldığın programlar için gönderilen, yanıt bekleyen memnuniyet anketleri.
/// Yanıtlanan anket bu ekranda "Yanıtlandı" olarak kalır; sunucu bir sonraki yüklemede onu artık döndürmez.
class SurveysViewModel extends LoadableViewModel<List<SurveySummary>> {
  SurveysViewModel(this._repo);

  final SurveyRepository _repo;
  final _answered = <String>{};

  bool isAnswered(String id) => _answered.contains(id);

  @override
  Future<ApiResult<List<SurveySummary>>> fetch() => _repo.pending();

  @override
  bool isEmpty(List<SurveySummary> data) => data.isEmpty;

  void markAnswered(String id) {
    if (_answered.add(id)) notify();
  }
}
