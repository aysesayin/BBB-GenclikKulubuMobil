import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/profile/survey.dart';

/// Program memnuniyet anketleri: yanıt bekleyenler, form, yanıt gönderme.
class SurveyService {
  SurveyService(this._client);

  final DioClient _client;

  Future<ApiResult<List<SurveySummary>>> pending() =>
      _client.get(ApiEndpoints.surveys, parse: (d) => Json.list(d, SurveySummary.fromJson), cacheKey: 'surveys.pending');

  Future<ApiResult<SurveyForm>> form(String id) => _client.get(ApiEndpoints.survey(id), parse: (d) => SurveyForm.fromJson(Json.map(d)));

  /// Başarıda yanıtın BU'AN ödül önizlemesi (canlı `buanKazanim`); mock'ta ödül yok (null).
  Future<ApiResult<SurveyBuanReward?>> submit(String id, List<SurveyAnswer> answers) => _client.post(
    ApiEndpoints.submitSurvey(id),
    body: {'answers': [for (final a in answers) a.toJson()]},
    parse: (_) => null,
  );
}
