import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../data/repositories/survey_repository.dart';

/// Anket formu: yanıtlar burada tutulur; zorunlu sorular dolmadan gönderilemez.
class SurveyFormViewModel extends LoadableViewModel<SurveyForm> {
  SurveyFormViewModel(this._repo, this.id);

  final SurveyRepository _repo;
  final String id;

  /// Açık uçlu yanıt sınırı: sunucu metni 1000 karakterde keser (`AnketYaniti.MetinYaniti`).
  static const maxTextLength = 1000;

  final _answers = <String, SurveyAnswer>{};

  bool _sending = false;
  bool get sending => _sending;

  AppException? _error;
  AppException? get error => _error;

  @override
  Future<ApiResult<SurveyForm>> fetch() => _repo.form(id);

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

  /// Yalnız doldurulan sorular gönderilir, metinler kırpılır. Başarıda true; hata [error]'da kalır.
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
      _error = error;
      notify();
      return false;
    }
    notify();
    return true;
  }
}
