import '../../../../core/base/base_view_model.dart';
import '../../../../data/models/profile/discount.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../data/models/profile/user_document.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../data/repositories/survey_repository.dart';

/// Süresi yakında dolacak belge ve kalan günü (0 = bugün son gün).
typedef ExpiringDocument = ({UserDocument document, int daysLeft});

/// Profil'deki "Yapılacaklar" kartı (site Hesabım kartı): yanıt bekleyen program anketleri, [documentDays] gün içinde
/// süresi dolacak belgeler ve sonucu beklenen indirim başvuruları. Ödeme ve yer teklifi burada yok: onlar her sekmenin
/// üstündeki şeritte. İş yoksa ([isEmpty]) kart çizilmez; okunamayan kaynak yok sayılır.
class ProfileTodoViewModel extends BaseViewModel {
  ProfileTodoViewModel(this._profile, this._surveyRepo, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// Süresi bu kadar gün içinde dolan belge iş sayılır (site ile aynı).
  static const documentDays = 30;

  final ProfileRepository _profile;
  final SurveyRepository _surveyRepo;
  final DateTime Function() _now;

  List<SurveySummary> _surveys = const [];
  List<ExpiringDocument> _documents = const [];
  List<UserDiscount> _discounts = const [];

  List<SurveySummary> get surveys => _surveys;
  List<ExpiringDocument> get documents => _documents;
  List<UserDiscount> get discounts => _discounts;

  int get count => _surveys.length + _documents.length + _discounts.length;
  bool get isEmpty => count == 0;

  Future<void> load() async {
    final (surveys, documents, discounts) = await (_surveyRepo.pending(), _profile.documents(), _profile.discounts()).wait;
    if (isDisposed) return;
    // Genel anket (herkese yayımlanan) kişiye ayrılmış iş değildir; "Anketler" satırında sayılır.
    _surveys = [for (final s in surveys.dataOrNull ?? const <SurveySummary>[]) if (!s.general && !s.answered) s];
    _documents = [
      for (final d in documents.dataOrNull ?? const <UserDocument>[])
        if (_daysLeft(d) case final days? when days >= 0 && days <= documentDays) (document: d, daysLeft: days),
    ]..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    _discounts = [for (final d in discounts.dataOrNull ?? const <UserDiscount>[]) if (d.status == DiscountStatus.pending) d];
    notify();
  }

  int? _daysLeft(UserDocument d) {
    final until = d.validUntil;
    if (until == null || d.state != DocumentState.active) return null;
    final now = _now();
    // UTC günleri: yaz saati geçişinde fark 23 saate düşmesin.
    return DateTime.utc(until.year, until.month, until.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }
}
