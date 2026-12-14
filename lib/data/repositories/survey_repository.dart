import '../../core/network/api_result.dart';
import '../models/profile/survey.dart';
import '../services/survey_service.dart';

abstract interface class SurveyRepository {
  Future<ApiResult<List<SurveySummary>>> pending();
  Future<ApiResult<SurveyForm>> form(String id);

  /// Başarıda yanıtın BU'AN ödül önizlemesi ([SurveyBuanReward]; eşleşen görev yoksa null).
  Future<ApiResult<SurveyBuanReward?>> submit(String id, List<SurveyAnswer> answers);
}

class SurveyRepositoryImpl implements SurveyRepository {
  SurveyRepositoryImpl(this._service);

  final SurveyService _service;

  @override
  Future<ApiResult<List<SurveySummary>>> pending() => _service.pending();

  @override
  Future<ApiResult<SurveyForm>> form(String id) => _service.form(id);

  @override
  Future<ApiResult<SurveyBuanReward?>> submit(String id, List<SurveyAnswer> answers) => _service.submit(id, answers);
}
