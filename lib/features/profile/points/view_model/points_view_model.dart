import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/buan/buan_transaction.dart';
import '../../../../data/repositories/buan_repository.dart';

/// Puanlarım: bu sistemde kazanılan puanlar (BU'AN görevi + program tamamlama), toplamlar ve sayfalama.
class PointsViewModel extends BaseViewModel {
  PointsViewModel(this._repo);

  final BuanRepository _repo;

  ViewState<List<BuanTransaction>> _state = const ViewIdle();
  ViewState<List<BuanTransaction>> get state => _state;

  /// Kişinin kendi yazılmış puanı ve onay/yazım bekleyen BU'AN puanı (ilk sayfadan).
  ({int earned, int pending})? _totals;
  ({int earned, int pending})? get totals => _totals;

  int? _nextPage;
  bool get hasMore => _nextPage != null;

  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;

  int _generation = 0;

  Future<void> load() async {
    final gen = ++_generation;
    _state = ViewLoading(previous: _state.dataOrNull);
    notify();
    final res = await _repo.points();
    if (isDisposed || gen != _generation) return;
    switch (res) {
      case Success(:final data, :final fromCache):
        _totals = (earned: data.earned, pending: data.pending);
        _nextPage = data.nextPage;
        _state = data.items.isEmpty ? const ViewEmpty() : ViewSuccess(data.items, fromCache: fromCache);
      case Failure(:final error):
        _state = ViewError(error, cached: _state.dataOrPrevious);
    }
    notify();
  }

  Future<void> refresh() => load();

  /// Liste sonuna yaklaşınca çağrılır.
  Future<void> loadMore() async {
    final current = _state;
    final page = _nextPage;
    if (_loadingMore || page == null || current is! ViewSuccess<List<BuanTransaction>>) return;
    final gen = _generation;
    _loadingMore = true;
    notify();
    final res = await _repo.points(page: page);
    if (isDisposed || gen != _generation) return;
    _loadingMore = false;
    if (res case Success(:final data)) {
      _nextPage = data.nextPage == page ? null : data.nextPage;
      final seen = current.data.map((t) => t.id).toSet();
      _state = ViewSuccess([...current.data, ...data.items.where((t) => !seen.contains(t.id))]);
    }
    notify();
  }
}
