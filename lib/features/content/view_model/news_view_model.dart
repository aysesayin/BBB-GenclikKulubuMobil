import 'dart:async';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/more_backoff.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/repositories/content_repository.dart';

/// Haber / duyuru listesi (`icerik/haberler|duyurular`, 20'şer sayfa) + kategori süzgeci (`icerik/kategoriler?tip=`).
class NewsViewModel extends BaseViewModel {
  NewsViewModel(this._repo, {this.kind = NewsKind.news});

  final ContentRepository _repo;
  NewsKind kind;

  static const pageSize = 20;

  ViewState<List<NewsItem>> _state = const ViewIdle();
  ViewState<List<NewsItem>> get state => _state;

  List<ContentCategory> _categories = const [];
  List<ContentCategory> get categories => _categories;

  /// Seçili kategori slug'ı; null = hepsi.
  String? _category;
  String? get category => _category;

  bool _hasMore = false, _loadingMore = false;
  bool get loadingMore => _loadingMore;
  bool get canLoadMore => _hasMore && !_loadingMore && _state is ViewSuccess;

  /// Başarısız sayfadan sonra kaydırma hemen yeniden istemez.
  final _more = MoreBackoff();

  int _seq = 0;

  /// Bu ekran kurulduğundaki bellek kaydı kuşağı ([ScreenMemo]).
  final int _memoGen = ScreenMemo.generation;

  /// Tür + kategori başına ilk sayfanın bellek kaydı: sayfa yeniden açılınca iskelet yerine son liste hemen çizilir.
  Object get _memoSlot => (NewsViewModel, kind, _category);

  Future<void> load() async {
    final seq = ++_seq;
    final shown = _state.dataOrNull;
    final memo = shown == null ? ScreenMemo.recall(_memoSlot, _memoGen) : null;
    if (memo case final List<NewsItem> items) {
      _hasMore = false; // sonraki sayfa taze yanıttan sonra
      _state = ViewSuccess(items);
    } else {
      _state = ViewLoading(previous: shown);
    }
    _more.reset();
    notify();
    final newsF = _repo.news(kind: kind, category: _category, limit: pageSize);
    // Kategoriler listeyi bekletmez: gelince süzgeç satırı ayrıca çizilir.
    if (_categories.isEmpty) unawaited(_loadCategories());
    final r = await newsF;
    if (isDisposed || seq != _seq) return;
    _state = switch (r) {
      Success(:final data) when data.isEmpty => const ViewEmpty(),
      Success(:final data, :final fromCache) => ViewSuccess(data, fromCache: fromCache),
      Failure(:final error, :final cached) => ViewError(error, cached: cached),
    };
    if (r case Success(:final data, fromCache: false)) ScreenMemo.remember(_memoSlot, data.isEmpty ? null : data, _memoGen);
    _hasMore = r is Success<List<NewsItem>> && r.data.length >= pageSize;
    notify();
  }

  Future<void> _loadCategories() async {
    final at = kind;
    final c = await _repo.newsCategories(at);
    if (isDisposed || kind != at) return;
    if (c case Success(:final data)) {
      _categories = data;
      notify();
    }
  }

  Future<void> selectCategory(String? slug) async {
    if (_category == slug) return;
    _category = slug;
    _state = const ViewIdle();
    await load();
  }

  /// Haber ↔ duyuru: kategoriler türe göre yeniden okunur.
  Future<void> selectKind(NewsKind value) async {
    if (kind == value) return;
    kind = value;
    _category = null;
    _categories = const [];
    _state = const ViewIdle();
    await load();
  }

  Future<void> loadMore() async {
    final current = _state.dataOrNull;
    if (!canLoadMore || current == null || _more.blocked) return;
    final seq = _seq;
    _loadingMore = true;
    notify();
    final r = await _repo.news(kind: kind, category: _category, offset: current.length, limit: pageSize);
    if (isDisposed || seq != _seq) return;
    _loadingMore = false;
    _more.record(r);
    if (r case Success(:final data)) {
      final seen = {for (final n in current) n.id};
      _state = ViewSuccess([...current, ...data.where((n) => seen.add(n.id))]);
      _hasMore = data.length >= pageSize;
    }
    notify();
  }
}
