import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/survey.dart';
import '../survey_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/survey_mappers.dart';

/// Canlı memnuniyet anketleri: `anket/bekleyenler` → `anket/{gonderimId}` → `anket/{gonderimId}/yanit`.
/// Anket program bitince yalnız katılanlara otomatik gönderilir; BU'AN ödülü yok, sonuçlar vatandaşa gösterilmez.
class LiveSurveyService extends SurveyService {
  LiveSurveyService(super.live) : _live = live;

  final DioClient _live;

  /// Yalnız şu an yanıtlanabilenler (süresi geçmemiş, yanıtlanmamış), son güne göre sıralı.
  @override
  Future<ApiResult<List<SurveySummary>>> pending() =>
      _live.get(LiveEndpoints.pendingSurveys, parse: (d) => Json.list(d, SurveyMappers.summary), cacheKey: 'surveys.pending');

  @override
  Future<ApiResult<SurveyForm>> form(String id) => _live.get(LiveEndpoints.survey(id), parse: (d) => SurveyMappers.form(Json.map(d)));

  /// Zorunlu soru eksik, yanıt tipi uyumsuz, süre dolmuş ya da zaten yanıtlanmışsa sunucu 422 döner → [Failure].
  /// 200 gövdesinde `basarili: false` gelirse de aynı biçimde hata sayılır.
  @override
  Future<ApiResult<void>> submit(String id, List<SurveyAnswer> answers) async {
    final r = await _live.post(
      LiveEndpoints.surveyAnswer(id),
      body: {'yanitlar': [for (final a in answers) SurveyMappers.answer(a)]},
      parse: (d) => d is Map ? d.cast<String, dynamic>() : const <String, dynamic>{},
    );
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) when data['basarili'] == false => Failure(
        ValidationException(code: ContentMappers.str(data['hataKodu'], 'anket.yanit'), serverMessage: data['mesaj'] as String?),
      ),
      Success() => const Success(null),
    };
  }
}
