import 'dart:async';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/more_backoff.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/search/search_response.dart';
import '../../../data/models/search/search_result.dart';
import '../../../data/repositories/search_repository.dart';

/// Başlıklı sonuç grubu ("YERLER" …): [total] sunucudaki eşleşme sayısı, [items] gösterilenler.
class SearchGroup {
  const SearchGroup(this.category, this.total, this.items);
  final String category;
  final int total;
  final List<SearchResult> items;
}

/// B2 · Arama (canlıda `GET arama`, backend `docs/entegrasyon/mobil-arama.md`): 250 ms debounce, bu oturumdaki son
/// aramalar, sık arananlar, sunucunun sırasıyla gruplu sonuçlar (sekme rozeti = grup toplamı), sekmede sayfalı liste,
/// boş sonuçta "Bunu mu demek istedin" önerisi. Arama raporu: klavyeden arama / etikete dokunma `niyet=SAYFA` ile bir
/// kez sayılır; yazarken gelen öneri sayılmaz; sonuca dokunma `arama/tiklama` (sayılmamış sorguda `niyet: SAYFA`).
class SearchViewModel extends BaseViewModel {
  SearchViewModel(this._repo, {this.debounce = const Duration(milliseconds: 250)});

  final SearchRepository _repo;
  final Duration debounce;

  Timer? _timer;
  int _seq = 0, _pageSeq = 0;

  String _query = '';
  String get query => _query;
  bool get hasQuery => _query.trim().isNotEmpty;

  /// Arama raporunda sayılmış son sorgu (aynı sorgu ikinci kez sayılmaz).
  String? _counted;

  List<String> _recent = const [];
  List<String> get recent => _recent;

  List<String> _popular = const [];
  List<String> get popular => _popular;

  ViewState<SearchResponse> _results = const ViewIdle();
  ViewState<SearchResponse> get results => _results;

  /// Seçili sekme (grup kodu); null = Tümü.
  String? _category;
  String? get category => _category;

  /// Seçili sekmenin sayfalı listesi.
  List<SearchResult> _page = const [];
  bool _pageLoading = false;
  bool get pageLoading => _pageLoading;

  /// Başarısız sayfadan sonra kaydırma hemen yeniden istemez; boş dönen sayfa sekmenin sonudur (sayaç
  /// fazlasını gösterse bile her kaydırmada yeniden sorulmaz).
  final _more = MoreBackoff();
  bool _pageEnd = false;

  /// Son başarılı yanıtın başlıkları (öneri adayları için).
  List<SearchResult> _raw = const [];

  SearchResponse get _response => _results.dataOrNull ?? SearchResponse.empty;

  /// Sonuç boşken en yakın aday; yoksa null.
  String? get suggestion => _results is ViewSuccess<SearchResponse> && _response.groups.isEmpty
      ? suggestionFor(_query, [..._popular, ...titleWords(_raw)])
      : null;

  /// Sekmeler: yanıttaki gruplar, sunucunun sırasıyla.
  List<String> get categories => [for (final g in _response.groups) g.category];

  int countFor(String? category) =>
      category == null ? _response.total : _response.groups.where((g) => g.category == category).firstOrNull?.total ?? 0;

  /// Tümü: her grubun özet sonuçları; sekmede: o grubun sayfalı listesi.
  List<SearchGroup> get groups {
    final c = _category;
    if (c == null) return [for (final g in _response.groups) SearchGroup(g.category, g.total, g.items)];
    return [SearchGroup(c, countFor(c), _page)];
  }

  bool get canLoadMore => _category != null && !_pageLoading && !_pageEnd && _page.length < countFor(_category);

  Future<void> init() async {
    _recent = _repo.recentSearches();
    notify();
    if (await _repo.popularTags() case Success(:final data)) {
      _popular = data;
      notify();
    }
  }

  /// Her tuş vuruşunda çağrılır; istek [debounce] sonra atılır (öneri: raporda sayılmaz).
  void onQueryChanged(String value) {
    _timer?.cancel();
    _query = value;
    _category = null;
    if (!hasQuery) {
      _seq++;
      _results = const ViewIdle();
      notify();
      return;
    }
    notify();
    _timer = Timer(debounce, () => _run(value, countAsPage: false));
  }

  /// Klavyeden "ara", etiket ya da son aramaya dokunma: hemen arar, son aramalara ekler, raporda bir kez sayılır.
  Future<void> submit(String value) async {
    _timer?.cancel();
    _query = value;
    _category = null;
    if (!hasQuery) return onQueryChanged(value);
    await rememberQuery();
    await _run(value, countAsPage: _counted != value.trim());
  }

  void clear() => onQueryChanged('');

  /// Bir sonuç açıldığında sorguyu son aramalara ekler.
  Future<void> rememberQuery() async {
    if (!hasQuery) return;
    _recent = await _repo.addRecent(_query);
    notify();
  }

  /// Sonuca dokunma: son aramalara ekler ve tıklamayı arka planda bildirir (hedef yol gönderilmez).
  void onResultTap(SearchResult item) {
    unawaited(rememberQuery());
    final q = _query.trim();
    if (q.length < 2) return;
    final countAsPage = _counted != q;
    _counted = q;
    unawaited(_repo.reportClick(query: q, category: SearchCategories.of(item), countAsPage: countAsPage));
  }

  /// Adres adıyla gelen kurs/havuz/tenis sonucunun program kimliği (seans ekranı).
  Future<String?> programId(String slug) => _repo.programIdForSlug(slug);

  Future<void> removeRecent(String value) async {
    _recent = await _repo.removeRecent(value);
    notify();
  }

  Future<void> clearRecent() async {
    await _repo.clearRecent();
    _recent = const [];
    notify();
  }

  /// Sekme seçimi: Tümü özetten çizilir; grup sekmesi `kategori=` ile ilk sayfayı ister (raporda sayılmaz).
  Future<void> selectCategory(String? value) async {
    if (_category == value) return;
    _category = value;
    _page = value == null ? const [] : _response.groups.where((g) => g.category == value).firstOrNull?.items ?? const [];
    notify();
    if (value != null) await _loadPage(reset: true);
  }

  Future<void> loadMore() => canLoadMore && !_more.blocked ? _loadPage(reset: false) : Future.value();

  Future<void> _loadPage({required bool reset}) async {
    final c = _category;
    if (c == null) return;
    final seq = ++_pageSeq;
    _pageLoading = true;
    if (reset) {
      _more.reset();
      _pageEnd = false;
    }
    notify();
    final r = await _repo.grouped(_query.trim(), category: c, offset: reset ? 0 : _page.length);
    if (isDisposed || seq != _pageSeq || c != _category) return;
    _pageLoading = false;
    _more.record(r);
    if (r case Success(:final data)) {
      final items = data.groups.where((g) => g.category == c).firstOrNull?.items ?? const <SearchResult>[];
      final seen = <String>{};
      final before = reset ? 0 : _page.length;
      _page = [...(reset ? const <SearchResult>[] : _page), ...items].where((i) => seen.add('${i.type.name}:${i.id}')).toList();
      _pageEnd = !reset && _page.length == before;
    }
    notify();
  }

  Future<void> _run(String value, {required bool countAsPage}) async {
    final seq = ++_seq;
    _pageSeq++;
    _pageLoading = false;
    _pageEnd = false;
    _more.reset();
    _results = ViewLoading(previous: _results.dataOrNull);
    notify();
    final q = value.trim();
    final r = await _repo.grouped(q, countAsPage: countAsPage);
    if (isDisposed || seq != _seq) return;
    if (countAsPage && r is Success) _counted = q;
    _results = switch (r) {
      Success(:final data) => ViewSuccess(data),
      Failure(:final error) => ViewError(error),
    };
    if (r case Success(:final data)) _raw = data.items;
    notify();
  }

  /// Başlıklardaki ≥ 4 harfli sözcükler (öneri adayı).
  static Iterable<String> titleWords(List<SearchResult> items) =>
      items.expand((e) => e.title.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))).where((w) => w.length >= 4);

  /// Normalize edilmiş içerme ya da Levenshtein uzaklığı (≤ 1 kısa, ≤ 2 uzun sorguda) ile en yakın aday.
  // TODO(varsayım): Öneri eşiği: 4 harfe kadar 1, üstü 2 düzenleme; sorgu < 3 harf → öneri yok.
  static String? suggestionFor(String query, Iterable<String> candidates) {
    final q = trLower(query.trim());
    if (q.length < 3) return null;
    final limit = q.length <= 4 ? 1 : 2;
    String? best;
    var bestScore = limit + 1;
    final seen = <String>{};
    for (final c in candidates) {
      final n = trLower(c.trim());
      if (n.length < 3 || n == q || !seen.add(n)) continue;
      final d = n.contains(q) || q.contains(n) ? 1 : levenshtein(q, n);
      if (d < bestScore) {
        bestScore = d;
        best = c.trim();
      }
    }
    return best;
  }

  static int levenshtein(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = [i, ...List<int>.filled(b.length, 0)];
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
