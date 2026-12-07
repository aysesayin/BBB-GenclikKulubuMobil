import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/my_rating.dart';
import '../../../../data/repositories/profile_repository.dart';

/// Profil › Değerlendirmelerim.
class RatingsViewModel extends LoadableViewModel<List<MyRating>> {
  RatingsViewModel(this._repo);

  final ProfileRepository _repo;

  @override
  Future<ApiResult<List<MyRating>>> fetch() => _repo.myRatings();
}

/// Puanlama formu: hakkı denetler, varsa mevcut değerlendirmeyle doldurur; ikinci gönderim günceller.
class RateFormViewModel extends BaseViewModel {
  RateFormViewModel(this._repo, {required this.target, required this.targetId, this.lessonId});

  final ProfileRepository _repo;
  final RatingTarget target;
  final String targetId;
  final String? lessonId;

  bool _loading = true;
  bool get loading => _loading;

  RatingEligibility? _eligibility;
  bool get allowed => _eligibility?.allowed ?? false;
  String? get deniedMessage => _eligibility?.message;
  bool get isUpdate => _eligibility?.existing != null;

  int _score = 0;
  int get score => _score;
  String comment = '';
  bool _anonymous = false;
  bool get anonymous => _anonymous;

  bool _submitting = false;
  bool get submitting => _submitting;

  AppException? _error;
  AppException? get error => _error;

  Future<void> load() async {
    final r = await _repo.ratingEligibility(target, targetId, lessonId: lessonId);
    if (isDisposed) return;
    _loading = false;
    switch (r) {
      case Success(:final data):
        _eligibility = data;
        if (data.existing case final e?) {
          _score = e.score;
          comment = e.comment;
          _anonymous = e.anonymous;
        }
      case Failure(:final error):
        _error = error;
    }
    notify();
  }

  void setScore(int v) {
    _score = v.clamp(1, 5);
    notify();
  }

  void setAnonymous(bool v) {
    _anonymous = v;
    notify();
  }

  /// true → kaydedildi.
  Future<bool> submit() async {
    if (_submitting || _score < 1 || !allowed) return false;
    _submitting = true;
    _error = null;
    notify();
    final text = comment.trim();
    final r = await _repo.rate(
      target: target,
      targetId: targetId,
      score: _score,
      lessonId: lessonId,
      comment: text.isEmpty ? null : text,
      anonymous: _anonymous,
    );
    if (isDisposed) return r is Success;
    _submitting = false;
    if (r case Failure(:final error)) _error = error;
    notify();
    return r is Success;
  }
}
