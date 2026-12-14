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

  /// Genel anketin uygulama içi kimliği: gönderim kimliğiyle karışmasın diye önekli şablon kimliği.
  static const generalPrefix = 'genel-';

  static String? generalTemplateId(String id) => id.startsWith(generalPrefix) ? id.substring(generalPrefix.length) : null;

  /// `GenelAnketGorunumu {sablonId, ad, aciklama, yayinBitisAni, yanitlandi, sorular}` → [SurveyForm].
  static SurveyForm generalForm(Map<String, dynamic> j) {
    final rows = [for (final q in (j['sorular'] as List?) ?? const []) (q as Map).cast<String, dynamic>()]
      ..sort((a, b) => _order(a).compareTo(_order(b)));
    return SurveyForm(
      id: '$generalPrefix${ContentMappers.str(j['sablonId'])}',
      title: ContentMappers.str(j['ad']),
      description: _text(j['aciklama']),
      deadline: _date(j['yayinBitisAni']),
      answerable: j['yanitlandi'] != true,
      general: true,
      questions: [for (final q in rows) question(q)],
    );
  }

  static SurveySummary generalSummary(SurveyForm f) =>
      SurveySummary(id: f.id, title: f.title, deadline: f.deadline, general: true, answered: !f.answerable);

  /// `AnketFormSorusu` → [SurveyQuestion].
  static SurveyQuestion question(Map<String, dynamic> j) => SurveyQuestion(
    id: ContentMappers.str(j['soruId']),
    text: ContentMappers.str(j['soruMetni']),
    type: questionTypes['${j['soruTipi']}'.toUpperCase()] ?? SurveyQuestionType.unknown,
    options: [for (final o in (j['secenekler'] as List?) ?? const []) '$o'],
    mandatory: j['zorunluMu'] == true,
  );

  /// `AnketBuanKazanimi {tutar, durum}` → [SurveyBuanReward]. `YAZILACAK` → hesaba kısa süre içinde yazılır;
  /// `ONAY_BEKLIYOR` → incelemede. Alan yoksa, tutar 0 ya da durum tanınmıyorsa null (rozet / bildirim yok).
  static SurveyBuanReward? buanReward(Object? v) {
    if (v is! Map) return null;
    final amount = switch (v['tutar']) {
      final num n => n.toInt(),
      final Object o => int.tryParse('$o') ?? 0,
      null => 0,
    };
    if (amount <= 0) return null;
    return switch ('${v['durum'] ?? ''}'.toUpperCase()) {
      'YAZILACAK' => SurveyBuanReward(amount: amount),
      'ONAY_BEKLIYOR' => SurveyBuanReward(amount: amount, pending: true),
      _ => null,
    };
  }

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
