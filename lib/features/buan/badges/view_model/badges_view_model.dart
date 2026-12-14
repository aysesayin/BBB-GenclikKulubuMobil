import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/buan/buan_badge.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../view_model/soon_when_unavailable.dart';

/// E5 · Rozetler: kazanılanlar önce, sonra kilitliler (sunucu sırası korunur).
///
/// Canlıda rozet ucu yok ya da kapalı ([soon]): sayfa açık durmaz, BU'AN'a döner (`LeaveWhenUnavailable`).
class BadgesViewModel extends LoadableViewModel<List<BuanBadge>> with SoonWhenUnavailable<List<BuanBadge>> {
  BadgesViewModel(this._repo);

  final BuanRepository _repo;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<List<BuanBadge>>> fetch() async =>
      (await _repo.badges()).map((list) => [...list.where((b) => b.earned), ...list.where((b) => !b.earned)]);

  @override
  bool isEmpty(List<BuanBadge> data) => data.isEmpty;

  List<BuanBadge> get badges => state.dataOrNull ?? const [];
  int get earnedCount => badges.where((b) => b.earned).length;
  int get total => badges.length;
  double get progress => total == 0 ? 0 : earnedCount / total;
}
