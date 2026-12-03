import 'package:freezed_annotation/freezed_annotation.dart';

part 'survey.freezed.dart';
part 'survey.g.dart';

/// Anket sorusunun yanıt biçimi: 1–5 puan, evet/hayır, seçeneklerden biri, serbest metin.
enum SurveyQuestionType {
  @JsonValue('rating')
  rating,
  @JsonValue('yesNo')
  yesNo,
  @JsonValue('choice')
  choice,
  @JsonValue('text')
  text,
  unknown,
}

/// Yanıt bekleyen memnuniyet anketi. [id] gönderim kimliğidir (anket programa katılana ayrı ayrı gönderilir).
@freezed
abstract class SurveySummary with _$SurveySummary {
  const factory SurveySummary({
    required String id,

    /// Program silinmişse null → "Program anketi".
    String? programName,

    /// Son yanıt günü.
    DateTime? deadline,
  }) = _SurveySummary;

  factory SurveySummary.fromJson(Map<String, dynamic> json) => _$SurveySummaryFromJson(json);
}

@freezed
abstract class SurveyQuestion with _$SurveyQuestion {
  const factory SurveyQuestion({
    required String id,
    required String text,
    @JsonKey(unknownEnumValue: SurveyQuestionType.unknown) @Default(SurveyQuestionType.unknown) SurveyQuestionType type,

    /// Yalnız seçmeli soruda dolu.
    @Default(<String>[]) List<String> options,
    @Default(false) bool mandatory,
  }) = _SurveyQuestion;

  factory SurveyQuestion.fromJson(Map<String, dynamic> json) => _$SurveyQuestionFromJson(json);
}

/// Anket formu; sorular gösterim sırasıyla.
@freezed
abstract class SurveyForm with _$SurveyForm {
  const factory SurveyForm({
    required String id,
    required String title,
    String? description,
    String? programName,
    DateTime? deadline,
    @Default(<SurveyQuestion>[]) List<SurveyQuestion> questions,

    /// Süresi dolmuş ya da yanıtlanmışsa false: form yalnız okunur.
    @Default(true) bool answerable,
  }) = _SurveyForm;

  factory SurveyForm.fromJson(Map<String, dynamic> json) => _$SurveyFormFromJson(json);
}

/// Tek soruya verilen yanıt: puan sorusunda [rating], diğerlerinde [text] (evet/hayır → [yes] / [no]).
@freezed
abstract class SurveyAnswer with _$SurveyAnswer {
  const factory SurveyAnswer({required String questionId, int? rating, String? text}) = _SurveyAnswer;

  factory SurveyAnswer.fromJson(Map<String, dynamic> json) => _$SurveyAnswerFromJson(json);

  /// Evet / hayır sorusunun sunucuya giden değerleri.
  static const yes = 'EVET';
  static const no = 'HAYIR';
}
