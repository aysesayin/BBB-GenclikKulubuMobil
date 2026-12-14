import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/repositories/account_extras_repository.dart';

/// Profil › Karnem (`GET karnem`): öncelik puanı, kayıt hakkı, puan geçmişi (yeniden eskiye) ve kurallar.
class ReportCardViewModel extends LoadableViewModel<ReportCard> {
  ReportCardViewModel(this._repo);

  final AccountExtrasRepository _repo;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<ReportCard>> fetch() async {
    final r = await _repo.reportCard();
    return r.map(
      (card) => ReportCard(
        score: card.score,
        delayMinutes: card.delayMinutes,
        permission: card.permission,
        rules: card.rules,
        history: [...card.history]..sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0))),
      ),
    );
  }

  /// Puan çubuğunun doluluğu (0–1); üst sınır kurallardan, yoksa 100.
  double get fill {
    final card = state.dataOrNull;
    if (card == null) return 0;
    final max = (card.rules?.max ?? 0) > 0 ? card.rules!.max : 100;
    return (card.score / max).clamp(0, 1).toDouble();
  }
}
