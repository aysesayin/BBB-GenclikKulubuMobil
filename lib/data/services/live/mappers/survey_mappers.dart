import '../../../models/profile/survey.dart';
import 'content_mappers.dart';

/// `anket/*` DTO'ları → anket modelleri. Kurallar sunucuyla aynı (`AnketServisi.TipiDogrula`):
/// puan sorusu `puan` 1–5, evet/hayır `metin` "EVET"/"HAYIR", seçmeli `metin` seçeneklerden biri, açık uçlu `metin`.
abstract final class SurveyMappers {
  /// `AnketSoruTipi`; sunucu adı döner, sayı gelirse de (1–4) tanınır.
  static const questionTypes = {
    'PUAN_1_5': SurveyQuestionType.rating,
    'EVET_HAYIR': SurveyQuestionType.yesNo,
    'SECIM': SurveyQuestionType.choice,
    'ACIK_UCLU': SurveyQuestionType.text,
    '1': SurveyQuestionType.rating,
    '2': SurveyQuestionType.yesNo,
    '3': SurveyQuestionType.choice,
    '4': SurveyQuestionType.text,
  };

  /// `AnketOzeti` → [SurveySummary].
  static SurveySummary summary(Map<String, dynamic> j) => SurveySummary(
    id: ContentMappers.str(j['gonderimId']),
    programName: _text(j['programAdi']),
    deadline: _date(j['sonGecerlilik']),
  );

  /// `AnketFormu` → [SurveyForm]; sorular `siraNo`'ya göre dizilir.
  static SurveyForm form(Map<String, dynamic> j) {
    final rows = [for (final q in (j['sorular'] as List?) ?? const []) (q as Map).cast<String, dynamic>()]
      ..sort((a, b) => _order(a).compareTo(_order(b)));
    return SurveyForm(
      id: ContentMappers.str(j['gonderimId']),
      title: ContentMappers.str(j['anketAdi']),
      description: _text(j['aciklama']),
      programName: _text(j['programAdi']),
      deadline: _date(j['sonGecerlilik']),
      answerable: j['yanitlanabilirMi'] != false,
      questions: [for (final q in rows) question(q)],
    );
  }

  /// `AnketFormSorusu` → [SurveyQuestion].
  static SurveyQuestion question(Map<String, dynamic> j) => SurveyQuestion(
    id: ContentMappers.str(j['soruId']),
    text: ContentMappers.str(j['soruMetni']),
    type: questionTypes['${j['soruTipi']}'.toUpperCase()] ?? SurveyQuestionType.unknown,
    options: [for (final o in (j['secenekler'] as List?) ?? const []) '$o'],
    mandatory: j['zorunluMu'] == true,
  );

  /// [SurveyAnswer] → `SoruYaniti {soruId, puan?, metin?}`.
  static Map<String, dynamic> answer(SurveyAnswer a) => {
    'soruId': a.questionId,
    if (a.rating != null) 'puan': a.rating,
    if (a.text != null) 'metin': a.text,
  };

  static int _order(Map<String, dynamic> q) => (q['siraNo'] as num?)?.toInt() ?? 0;

  static String? _text(Object? v) {
    final s = ContentMappers.str(v).trim();
    return s.isEmpty ? null : s;
  }

  static DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
}
