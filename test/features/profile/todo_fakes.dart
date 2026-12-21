import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/survey_repository.dart';
import 'package:mocktail/mocktail.dart';

/// Bekleyen anketleri elle verilen sahte depo (Profil'deki Yapılacaklar kartı).
class FakeSurveyRepository extends Fake implements SurveyRepository {
  FakeSurveyRepository([this.items = const []]);

  List<SurveySummary> items;

  @override
  Future<ApiResult<List<SurveySummary>>> pending() async => Success(items);
}
