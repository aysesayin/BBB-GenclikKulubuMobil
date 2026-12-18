import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../data/repositories/survey_repository.dart';
import '../../../../data/services/live/mappers/survey_mappers.dart';
import '../../../buan/points/buan_points_store.dart';
import '../../../buan/tasks/buan_task_events.dart';

/// Anket formu: yanıtlar burada tutulur; zorunlu sorular dolmadan gönderilemez.
class SurveyFormViewModel extends LoadableViewModel<SurveyForm> {
  SurveyFormViewModel(this._repo, this.id, {BuanPointsStore? points}) : _points = points;

  final SurveyRepository _repo;
  final String id;

  /// Ortak BU'AN puanı: kazanım önizlemesi buraya bildirilir, sayfalardaki "yolda" uyarısı hemen görünür.
  final BuanPointsStore? _points;

  /// Sunucu kodu: anket bu kişi tarafından daha önce yanıtlanmış.
  static const alreadyAnswered = 'anket.zaten_yanitlandi';

  /// Servis kodu: şablon kimliğiyle açılan genel anket (`genel-<şablon>`) genel anket listesinde yok.
  static const notFound = 'anket.bulunamadi';

  /// Açık uçlu yanıt sınırı: sunucu metni 1000 karakterde keser (`AnketYaniti.MetinYaniti`).
  static const maxTextLength = 1000;

  final _answers = <String, SurveyAnswer>{};

  bool _sending = false;
  bool get sending => _sending;

  AppException? _error;
  AppException? get error => _error;

  /// Son gönderimin BU'AN kazanımı (`buanKazanim`; anket bir BU'AN görevine bağlı değilse null).
  SurveyBuanReward? _reward;
  SurveyBuanReward? get reward => _reward;

  @override
  Future<ApiResult<SurveyForm>> fetch() => _repo.form(id);

  /// Şablon kimliğiyle açılan anket (BU'AN ANKET görevi, Keşfet kartı) genel anketlerde yok: şablon bir program
  /// anketinin, yayın süresi bitmiş ya da kişinin yaşına uymuyor. Yeniden denemek işe yaramaz; ekran anket listesine
  /// geçer (sözleşme §6.4: "eşleşmezse anket listesi").
  bool get showListInstead => switch (state) {
    ViewError(error: NotFoundException(code: notFound), cached: null) => SurveyMappers.generalTemplateId(id) != null,
    _ => false,
  };

  SurveyAnswer? answerOf(String questionId) => _answers[questionId];

  void setRating(SurveyQuestion q, int value) => _set(SurveyAnswer(questionId: q.id, rating: value.clamp(1, 5)));

  /// Evet/hayır ve seçmeli soruda seçilen değer, açık uçluda yazılan metin. Boş metin yanıtı siler.
  void setText(SurveyQuestion q, String value) {
    if (value.trim().isNotEmpty) {
      _set(SurveyAnswer(questionId: q.id, text: value));
    } else if (_answers.remove(q.id) != null) {
      _changed();
    }
  }

  void _set(SurveyAnswer a) {
    _answers[a.questionId] = a;
    _changed();
  }

  void _changed() {
    _error = null;
    notify();
  }

  static bool isAnswered(SurveyQuestion q, SurveyAnswer? a) =>
      q.type == SurveyQuestionType.rating ? a?.rating != null : (a?.text?.trim() ?? '').isNotEmpty;

  /// Henüz yanıtlanmamış zorunlu soru sayısı ("2 zorunlu soru kaldı").
  int get missingRequired =>
      (state.dataOrNull?.questions ?? const <SurveyQuestion>[]).where((q) => q.mandatory && !isAnswered(q, _answers[q.id])).length;

  bool get canSubmit => (state.dataOrNull?.answerable ?? false) && missingRequired == 0 && !_sending;

  /// Yalnız doldurulan sorular gönderilir, metinler kırpılır. Başarıda true (kazanım [reward]'da); hata [error]'da
  /// kalır. Kazanım varsa BU'AN listesi ve bakiye sessizce yenilenir.
  Future<bool> submit() async {
    final form = state.dataOrNull;
    if (form == null || !canSubmit) return false;
    final answers = [
      for (final q in form.questions)
        if (_answers[q.id] case final a? when isAnswered(q, a))
          q.type == SurveyQuestionType.rating
              ? SurveyAnswer(questionId: q.id, rating: a.rating)
              : SurveyAnswer(questionId: q.id, text: a.text!.trim()),
    ];
    _sending = true;
    _error = null;
    notify();
    final result = await _repo.submit(form.id, answers);
    if (isDisposed) return false;
    _sending = false;
    if (result case Failure(:final error)) {
      // Daha önce (başka cihazda) yanıtlanmış: form salt okunur olur, "yanıtlanamıyor" notu çıkar.
      if (error case ValidationException(code: alreadyAnswered)) {
        state = ViewSuccess(form.copyWith(answerable: false));
      } else {
        _error = error;
      }
      notify();
      return false;
    }
    _reward = result.dataOrNull;
    if (_reward case final r?) {
      _points?.expect(r.amount, title: form.title);
      BuanTaskEvents.changed();
    }
    notify();
    return true;
  }
}
