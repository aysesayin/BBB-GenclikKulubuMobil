import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/survey.dart';
import '../survey_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/survey_mappers.dart';

/// Canlı anketler, iki kaynak tek listede:
/// - program memnuniyet anketi: `anket/bekleyenler` → `anket/{gonderimId}` → `anket/{gonderimId}/yanit` (program
///   bitince yalnız katılanlara gönderilir);
/// - genel anket: `anketler/genel` (sorularıyla gelir; yanıtlananlar `yanitlandi`) → `anketler/genel/{sablonId}/yanit`.
/// Yanıt bir BU'AN `ANKET` görevine uyuyorsa iki yanıt ucu da ödül önizlemesi döner (`buanKazanim`, sözleşme §6.6);
/// asıl kazanım sunucuda olayla işlenir. Sonuçlar vatandaşa gösterilmez.
class LiveSurveyService extends SurveyService {
  LiveSurveyService(super.live) : _live = live;

  final DioClient _live;

  /// Son okunan genel anketler (form ayrı uçtan okunmaz, listeyle gelir).
  final _general = <String, SurveyForm>{};

  /// Program anketleri (yanıtlanabilenler, son güne göre) + genel anketler (önce yanıtlanmamışlar). Genel anket
  /// listesi okunamazsa yalnız program anketleri döner.
  @override
  Future<ApiResult<List<SurveySummary>>> pending() async {
    final (program, general) = await (
      _live.get(LiveEndpoints.pendingSurveys, parse: (d) => Json.list(d, SurveyMappers.summary), cacheKey: 'surveys.pending'),
      _generalForms(),
    ).wait;
    final forms = general.dataOrNull ?? const <SurveyForm>[];
    final extra = [
      for (final f in forms.where((f) => f.answerable)) SurveyMappers.generalSummary(f),
      for (final f in forms.where((f) => !f.answerable)) SurveyMappers.generalSummary(f),
    ];
    return program.map((items) => [...items, ...extra]);
  }

  @override
  Future<ApiResult<SurveyForm>> form(String id) async {
    final templateId = SurveyMappers.generalTemplateId(id);
    if (templateId == null) return _live.get(LiveEndpoints.survey(id), parse: (d) => SurveyMappers.form(Json.map(d)));
    if (_general[id] case final f?) return Success(f);
    final r = await _generalForms();
    if (r case Failure(:final error)) return Failure(error);
    return switch (_general[id]) {
      final f? => Success(f),
      null => const Failure(NotFoundException(code: 'anket.bulunamadi')),
    };
  }

  /// Zorunlu soru eksik, yanıt tipi uyumsuz, süre dolmuş ya da zaten yanıtlanmışsa sunucu 422 döner → [Failure].
  /// 200 gövdesinde `basarili: false` gelirse de aynı biçimde hata sayılır. Başarıda yanıtın `buanKazanim`'ı
  /// ([SurveyMappers.buanReward]; eşleşen görev yoksa null).
  @override
  Future<ApiResult<SurveyBuanReward?>> submit(String id, List<SurveyAnswer> answers) async {
    final templateId = SurveyMappers.generalTemplateId(id);
    final r = await _live.post(
      templateId == null ? LiveEndpoints.surveyAnswer(id) : LiveEndpoints.generalSurveyAnswer(templateId),
      body: {
        'yanitlar': [for (final a in answers) SurveyMappers.answer(a)],
      },
      parse: (d) => d is Map ? d.cast<String, dynamic>() : const <String, dynamic>{},
    );
    final result = switch (r) {
      Failure(:final error) => Failure<SurveyBuanReward?>(error),
      Success(:final data) when data['basarili'] == false => Failure<SurveyBuanReward?>(
        ValidationException(code: ContentMappers.str(data['hataKodu'], 'anket.yanit'), serverMessage: data['mesaj'] as String?),
      ),
      Success(:final data) => Success<SurveyBuanReward?>(SurveyMappers.buanReward(data['buanKazanim'])),
    };
    final done = switch (result) {
      Success() || Failure(error: ValidationException(code: alreadyAnswered)) => true,
      _ => false,
    };
    if (templateId != null && done) {
      if (_general[id] case final f?) _general[id] = f.copyWith(answerable: false);
    }
    return result;
  }

  /// Sunucu kodu: genel anket bu kişi tarafından daha önce yanıtlanmış.
  static const alreadyAnswered = 'anket.zaten_yanitlandi';

  /// Profil "N açık" sayacı: yanıt bekleyen program anketleri + yanıtlanmamış genel anketler (anket listesiyle aynı
  /// önbellek anahtarları). Okunamayan kaynak 0 sayılır.
  static Future<ApiResult<int>> openCount(DioClient live) async {
    final (program, general) = await (
      live.get(LiveEndpoints.pendingSurveys, parse: (d) => _rows(d).length, cacheKey: 'surveys.pending'),
      live.get(
        LiveEndpoints.generalSurveys,
        parse: (d) => _rows(d).where((j) => j['yanitlandi'] != true).length,
        cacheKey: 'surveys.general',
      ),
    ).wait;
    return Success((program.dataOrNull ?? 0) + (general.dataOrNull ?? 0));
  }

  static List<Map<String, dynamic>> _rows(Object? d) => [
    for (final e in (d is Map ? d['kayitlar'] : d) as List? ?? const []) (e as Map).cast<String, dynamic>(),
  ];

  Future<ApiResult<List<SurveyForm>>> _generalForms() async {
    final r = await _live.get(
      LiveEndpoints.generalSurveys,
      parse: (d) => Json.list(d, SurveyMappers.generalForm),
      cacheKey: 'surveys.general',
    );
    if (r case Success(:final data)) {
      _general
        ..clear()
        ..addEntries(data.map((f) => MapEntry(f.id, f)));
    }
    return r;
  }
}
