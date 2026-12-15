import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/more_backoff.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';

/// Hediyelerim: alınan hediyeler ve durumları, sayfalı.
class MyGiftsViewModel extends BaseViewModel {
  MyGiftsViewModel(this._repo);

  final BuanRepository _repo;

  ViewState<List<MyGift>> _state = const ViewIdle();
  ViewState<List<MyGift>> get state => _state;

  int? _nextPage;
  bool get hasMore => _nextPage != null;
  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;

  /// Başarısız sayfadan sonra kaydırma hemen yeniden istemez.
  final _more = MoreBackoff();

  int _generation = 0;

  Future<void> load() async {
    final gen = ++_generation;
    _state = ViewLoading(previous: _state.dataOrNull);
    // Yarıda kalan sayfa isteği eski nesle ait; bayrağı burada bırakmazsak sonraki loadMore hiç çalışmaz.
    _loadingMore = false;
    _more.reset();
    notify();
    final res = await _repo.myGifts();
    if (isDisposed || gen != _generation) return;
    switch (res) {
      case Success(:final data, :final fromCache):
        _nextPage = data.nextPage;
        _state = data.items.isEmpty ? const ViewEmpty() : ViewSuccess(data.items, fromCache: fromCache);
      case Failure(:final error):
        _state = ViewError(error, cached: _state.dataOrPrevious);
    }
    notify();
  }

  Future<void> refresh() => load();

  Future<void> loadMore() async {
    final current = _state;
    final page = _nextPage;
    if (_loadingMore || page == null || current is! ViewSuccess<List<MyGift>>) return;
    if (_more.blocked) return;
    final gen = _generation;
    _loadingMore = true;
    notify();
    final res = await _repo.myGifts(page: page);
    if (isDisposed || gen != _generation) return;
    _loadingMore = false;
    _more.record(res);
    if (res case Success(:final data)) {
      _nextPage = data.nextPage == page ? null : data.nextPage;
      final seen = current.data.map((g) => g.id).toSet();
      _state = ViewSuccess([...current.data, ...data.items.where((g) => !seen.contains(g.id))]);
    }
    notify();
  }
}
