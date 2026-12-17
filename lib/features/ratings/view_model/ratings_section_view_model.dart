import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/profile/my_rating.dart';
import '../../../data/models/ratings/public_rating.dart';
import '../../../data/repositories/rating_repository.dart';

/// Detay ekranlarındaki "Değerlendirmeler" bölümü: ortalama, sayfalı yorumlar, faydalı işareti, bildirme.
/// Uç yoksa (mock, [UnavailableException]) bölüm hiç çizilmez ([hidden]).
class RatingsSectionViewModel extends LoadableViewModel<RatingPage> {
  RatingsSectionViewModel(this._repo, {required this.target, required this.targetId, this.pageSize = 10});

  final RatingRepository _repo;
  final RatingTarget target;
  final String targetId;
  final int pageSize;

  int _page = 1;
  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;

  final _busy = <String>{};
  bool isBusy(String id) => _busy.contains(id);

  bool get hidden => switch (state) {
    ViewError(error: UnavailableException()) => true,
    _ => false,
  };

  bool get hasMore {
    final p = state.dataOrNull;
    return p != null && p.items.length < p.total;
  }

  /// Detay sayfası bellekten anında açılırken bölüm de son yorumlarla hemen çizilir (iskelet ve kayma yok).
  @override
  Object? get memoKey => (target, targetId);

  @override
  Future<ApiResult<RatingPage>> fetch() {
    _page = 1;
    return _repo.list(target, targetId, size: pageSize);
  }

  /// Sonraki sayfa listeye eklenir; hata sessiz (düğme yeniden denenebilir), sonuç döner.
  Future<AppException?> loadMore() async {
    final current = state.dataOrNull;
    if (current == null || !hasMore || _loadingMore) return null;
    _loadingMore = true;
    notify();
    final r = await _repo.list(target, targetId, page: _page + 1, size: pageSize);
    if (isDisposed) return null;
    _loadingMore = false;
    switch (r) {
      case Success(:final data):
        _page++;
        final known = {for (final i in current.items) i.id};
        state = ViewSuccess(
          RatingPage(
            average: data.average,
            total: data.total,
            items: [...current.items, ...data.items.where((i) => !known.contains(i.id))],
          ),
        );
        return null;
      case Failure(:final error):
        notify();
        return error;
    }
  }

  /// İyimser: işaret ve sayı hemen değişir, sunucunun söylediği değerle düzeltilir; hata geri alır ve döner.
  Future<AppException?> toggleLike(String id) async {
    final item = _item(id);
    if (item == null || !_busy.add(id)) return null;
    _replace(item.copyWith(liked: !item.liked, helpfulCount: (item.helpfulCount + (item.liked ? -1 : 1)).clamp(0, 1 << 30)));
    final r = await _repo.like(id);
    _busy.remove(id);
    if (isDisposed) return null;
    switch (r) {
      case Success(:final data):
        _replace(item.copyWith(liked: data.liked, helpfulCount: data.helpfulCount));
        return null;
      case Failure(:final error):
        _replace(item);
        return error;
    }
  }

  /// Bildirilen yorum listede kalır ("Bildirildi"); yönetici inceler.
  Future<AppException?> report(String id) async {
    final item = _item(id);
    if (item == null || item.reported || !_busy.add(id)) return null;
    notify();
    final r = await _repo.report(id);
    _busy.remove(id);
    if (isDisposed) return null;
    if (r case Failure(:final error)) {
      notify();
      return error;
    }
    _replace(item.copyWith(reported: true));
    return null;
  }

  PublicRating? _item(String id) => state.dataOrNull?.items.where((i) => i.id == id).firstOrNull;

  void _replace(PublicRating next) {
    final page = state.dataOrNull;
    if (page == null) return;
    final fromCache = switch (state) {
      ViewSuccess(:final fromCache) => fromCache,
      _ => false,
    };
    state = ViewSuccess(
      RatingPage(average: page.average, total: page.total, items: [for (final i in page.items) i.id == next.id ? next : i]),
      fromCache: fromCache,
    );
  }
}
