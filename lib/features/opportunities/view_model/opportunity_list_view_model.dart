import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/opportunities/opportunity.dart';
import '../../../data/repositories/opportunity_repository.dart';

/// C1 · Fırsat listesi: kategori + filtre + arama + sonsuz kaydırma + iyimser favori.
///
/// Mock modu sorgu parametrelerini yok saydığı için filtreler istemcide de uygulanır.
class OpportunityListViewModel extends BaseViewModel {
  OpportunityListViewModel(this._repo, {DateTime Function()? clock}) : _now = clock ?? DateTime.now {
    _sub = _repo.events.listen(_onEvent);
  }

  final OpportunityRepository _repo;
  final DateTime Function() _now;
  late final StreamSubscription<OpportunityEvent> _sub;

  ViewState<List<Opportunity>> _state = const ViewIdle();
  ViewState<List<Opportunity>> get state => _state;

  List<Opportunity> _items = const [];
  List<OpportunityCategory> _categories = const [];
  List<OpportunityCategory> get categories => _categories;

  /// null → kategori filtresi yok (karo yeniden dokununca kalkar).
  String? _category;
  String? get category => _category;

  OpportunityFilter? _filter;
  OpportunityFilter? get filter => _filter;

  /// Arama en çok bu kadar karakter (sunucu daha uzununu reddeder).
  static const maxSearch = 100;

  /// Yazma bu kadar durunca sorulur (site ile aynı).
  static const searchDelay = Duration(milliseconds: 350);

  String _search = '';
  Timer? _searchTimer;

  /// Uygulanan arama metni; boş = arama yok.
  String get search => _search;

  int _page = 1;
  int _gen = 0;
  bool _hasMore = false;
  bool get hasMore => _hasMore;
  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;
  bool _loadMoreFailed = false;
  bool get loadMoreFailed => _loadMoreFailed;
  int? _total;

  /// Filtre uygulanmış, görünen liste.
  List<Opportunity> get visible {
    final now = _now();
    // Görünüm build başına 3 kez okuyor; girdiler (liste kimliği, kategori, filtre) ve dakika aynıysa süzmeyi/sıralamayı tekrarlama.
    final cached = _visibleMemo;
    if (cached != null &&
        identical(_memoItems, _items) &&
        _memoCategory == _category &&
        _memoFilter == _filter &&
        now.difference(_memoAt).inSeconds.abs() < 60) {
      return cached;
    }
    final out = _computeVisible(now);
    _visibleMemo = out;
    _memoItems = _items;
    _memoCategory = _category;
    _memoFilter = _filter;
    _memoAt = now;
    return out;
  }

  List<Opportunity>? _visibleMemo;
  List<Opportunity>? _memoItems;
  String? _memoCategory;
  OpportunityFilter? _memoFilter;
  DateTime _memoAt = DateTime.fromMillisecondsSinceEpoch(0);

  List<Opportunity> _computeVisible(DateTime now) {
    var list = _items.where((o) => _category == null || o.categoryId == _category);
    list = switch (_filter) {
      // Popüler sırası sunucudan: popülerler başta, kalanlar arkasında (site gibi, liste daralmaz).
      null || OpportunityFilter.popular => list,
      OpportunityFilter.newest => list.where((o) => o.isNew),
      OpportunityFilter.ending => list.where((o) => o.isEndingSoon(now)),
      OpportunityFilter.favorites => list.where((o) => o.isFavorite),
      OpportunityFilter.nearby => list.where((o) => o.distanceMeters != null),
    };
    final out = list.toList();
    if (_filter == OpportunityFilter.nearby) out.sort((a, b) => a.distanceMeters!.compareTo(b.distanceMeters!));
    return out;
  }

  /// Başlıktaki "N fırsat": sunucu daha fazlasını söylüyorsa onu, yoksa görüneni gösterir.
  int get count => _hasMore && _total != null ? _total! : visible.length;

  bool get isEmpty => _state.dataOrNull != null && visible.isEmpty;

  /// Bu ekran kurulduğundaki bellek kaydı kuşağı ([ScreenMemo]).
  final int _memoGen = ScreenMemo.generation;

  /// Kategori + filtre başına ilk sayfanın bellek kaydı: sekme yeniden açılınca iskelet yerine son liste hemen
  /// çizilir, istek arkada sürer ve taze yanıt yerini alır. Arama sonucu saklanmaz.
  Object get _memoSlot => (OpportunityListViewModel, _category, _filter, _search);
  Object? _shownSlot;

  Future<void> load() async {
    final gen = ++_gen;
    final shown = _state.dataOrNull;
    // Kategori ya da filtre değişince de o seçimin son listesi hemen çizilir; aynı listenin yenilemesinde (yüklenmiş
    // sonraki sayfalar kaybolmasın diye) kullanılmaz.
    final slot = _memoSlot;
    final memo = shown == null || slot != _shownSlot ? ScreenMemo.recall(slot, _memoGen) : null;
    _shownSlot = slot;
    if (memo case final List<Opportunity> items) {
      _items = items;
      _hasMore = false; // sonraki sayfa taze yanıttan sonra
      _state = ViewSuccess(items);
    } else {
      _state = ViewLoading(previous: shown);
    }
    // Yarıda kalan sayfa isteği eski nesle ait; bayrağı burada bırakmazsak sonraki loadMore hiç çalışmaz.
    _loadingMore = false;
    _loadMoreFailed = false;
    notify();
    if (_categories.isEmpty) unawaited(_loadCategories());
    final r = await _repo.list(category: _category, filter: _filter, search: _searchParam, page: 1);
    if (isDisposed || gen != _gen) return;
    switch (r) {
      case Success(:final data, :final meta, :final fromCache):
        _items = _dedupe(data);
        _page = 1;
        _hasMore = !fromCache && (meta?.hasMore ?? false);
        _total = meta?.total;
        _state = ViewSuccess(_items, fromCache: fromCache);
        if (!fromCache && _search.isEmpty) ScreenMemo.remember(_memoSlot, _items.isEmpty ? null : _items, _memoGen);
      case Failure(:final error, :final cached):
        if (cached != null) _items = cached;
        _hasMore = false;
        _state = ViewError(error, cached: cached);
    }
    notify();
  }

  Future<void> refresh() => load();

  /// Liste sonuna yaklaşınca (kaydırma) ve "Tekrar dene"de ([retry]) çağrılır. Sayfa alınamadıysa kaydırma yeniden
  /// istemez: her kaydırma karesi çevrimdışıyken art arda istek atar, liste her seferinde iki kez yeniden kurulurdu.
  /// Kişi "Tekrar dene"ye basar ya da liste yenilenir.
  Future<void> loadMore({bool retry = false}) async {
    if (!_hasMore || _loadingMore || _state is! ViewSuccess || (_loadMoreFailed && !retry)) return;
    final gen = _gen;
    _loadingMore = true;
    _loadMoreFailed = false;
    notify();
    final r = await _repo.list(category: _category, filter: _filter, search: _searchParam, page: _page + 1);
    if (isDisposed || gen != _gen) return;
    switch (r) {
      case Success(:final data, :final meta):
        _page++;
        _items = _dedupe([..._items, ...data]);
        _hasMore = (meta?.hasMore ?? false) && data.isNotEmpty;
        _total = meta?.total ?? _total;
        _state = ViewSuccess(_items);
      case Failure():
        _loadMoreFailed = true;
    }
    _loadingMore = false;
    notify();
  }

  /// Seçili karoya tekrar dokunmak kategoriyi kaldırır; "Tümü" karosu `null` gönderir.
  void selectCategory(String? id) {
    _category = id == _category ? null : id;
    load();
  }

  /// Seçili filtreye tekrar dokunmak filtreyi kaldırır.
  void toggleFilter(OpportunityFilter f) {
    _filter = _filter == f ? null : f;
    load();
  }

  void clearFilters() {
    _searchTimer?.cancel();
    _filter = null;
    _category = null;
    _search = '';
    load();
  }

  String? get _searchParam => _search.isEmpty ? null : _search;

  /// Arama kutusu: yazma durunca ([searchDelay]) sorulur; [now] klavyedeki "Ara" ve temizleme düğmesi için beklemez.
  void setSearch(String text, {bool now = false}) {
    _searchTimer?.cancel();
    final trimmed = text.trim();
    final next = trimmed.length > maxSearch ? trimmed.substring(0, maxSearch) : trimmed;
    if (now) return _applySearch(next);
    _searchTimer = Timer(searchDelay, () => _applySearch(next));
  }

  void _applySearch(String next) {
    if (isDisposed || next == _search) return;
    _search = next;
    load();
  }

  /// İyimser favori: önce arayüz, hata olursa geri alınır ve hata döner.
  Future<AppException?> toggleFavorite(String id) async {
    final current = _items.where((o) => o.id == id).firstOrNull;
    if (current == null) return null;
    final value = !current.isFavorite;
    _setFavorite(id, value);
    final r = await _repo.setFavorite(id, value: value);
    if (r case Failure(:final error)) {
      _setFavorite(id, !value);
      return error;
    }
    return null;
  }

  Future<void> _loadCategories() async {
    final r = await _repo.categories();
    if (isDisposed) return;
    if (r case Success(:final data)) {
      // En çok kullanılan önce (API `usageRank`, küçükten büyüğe).
      _categories = [...data]..sort((a, b) => a.usageRank.compareTo(b.usageRank));
      notify();
    }
  }

  void _onEvent(OpportunityEvent e) {
    if (e case FavoriteChanged(:final id, :final isFavorite)) _setFavorite(id, isFavorite);
  }

  void _setFavorite(String id, bool value) {
    if (!_items.any((o) => o.id == id && o.isFavorite != value)) return;
    _items = [for (final o in _items) o.id == id ? o.copyWith(isFavorite: value) : o];
    if (_state is ViewSuccess<List<Opportunity>>) {
      _state = ViewSuccess(_items, fromCache: (_state as ViewSuccess<List<Opportunity>>).fromCache);
    }
    notify();
  }

  static List<Opportunity> _dedupe(List<Opportunity> list) {
    final seen = <String>{};
    return [
      for (final o in list)
        if (seen.add(o.id)) o,
    ];
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _sub.cancel();
    super.dispose();
  }

  @visibleForTesting
  List<Opportunity> get items => _items;
}
